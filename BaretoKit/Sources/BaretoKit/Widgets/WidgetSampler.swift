import AppKit
import Darwin
import EventKit
import IOKit

@MainActor
public protocol WidgetSampling: AnyObject {
  /// The current values for a source, keyed by token name. A source that is not ready returns
  /// fewer keys; the template shows a dash for the missing ones.
  func values(for source: WidgetSource) async -> [String: String]
}

public final class FakeWidgetSampler: WidgetSampling {
  public var values: [String: String]
  public private(set) var requests: [WidgetSource] = []

  public init(values: [String: String] = [:]) { self.values = values }

  public func values(for source: WidgetSource) async -> [String: String] {
    requests.append(source)
    return values
  }
}

public enum CPUMath {
  /// Share of non-idle time between two cumulative tick samples (user, system, idle, nice).
  public static func usage(previous: [UInt32], current: [UInt32]) -> Double? {
    guard previous.count == 4, current.count == 4 else { return nil }
    // The counters wrap; wrapping subtraction keeps the deltas right across a wrap.
    let deltas = zip(current, previous).map { Double($0 &- $1) }
    let total = deltas.reduce(0, +)
    guard total > 0 else { return nil }
    return (total - deltas[2]) / total
  }
}

/// Reads live system values for widgets. Rates (CPU, network) are computed between two
/// consecutive samples, so their first reading is empty.
public final class SystemWidgetSampler: WidgetSampling {
  private var lastCPUTicks: [UInt32]?
  private var lastNetwork: (bytesIn: UInt64, bytesOut: UInt64, time: Date)?
  private let battery = BatteryFactSource()
  private let focus: FocusFactSource
  private let nowPlaying = NowPlayingMonitor()
  private let eventStore = EKEventStore()
  private var requestedCalendarAccess = false

  public init(focus: FocusFactSource) { self.focus = focus }

  public func values(for source: WidgetSource) async -> [String: String] {
    switch source {
    case .script(let command):
      let result = await ScriptRunner.run(command)
      let firstLine = result.output.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
      return ["output": firstLine]
    case .builtin(let builtin, let option):
      switch builtin {
      case .cpu: return cpu()
      case .gpu: return gpu()
      case .memory: return memory()
      case .network: return network()
      case .disk: return disk()
      case .battery: return batteryValues()
      case .nowPlaying:
        nowPlaying.start()
        return nowPlaying.values
      case .focus: return ["state": focus.isOn ? "On" : "Off"]
      case .nextEvent: return await nextEvent()
      case .clock: return clock(timeZone: option)
      }
    }
  }

  private func cpu() -> [String: String] {
    var info = host_cpu_load_info()
    var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
    let status = withUnsafeMutablePointer(to: &info) { pointer in
      pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
      }
    }
    guard status == KERN_SUCCESS else { return [:] }
    let ticks = [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3]
    defer { lastCPUTicks = ticks }
    guard let previous = lastCPUTicks, let usage = CPUMath.usage(previous: previous, current: ticks) else { return [:] }
    return ["percent": WidgetFormat.percent(usage)]
  }

  private func gpu() -> [String: String] {
    var iterator: io_iterator_t = 0
    guard
      IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS
    else { return [:] }
    defer { IOObjectRelease(iterator) }
    var highest: Int?
    while case let service = IOIteratorNext(iterator), service != 0 {
      defer { IOObjectRelease(service) }
      let statistics =
        IORegistryEntryCreateCFProperty(
          service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]
      if let utilization = statistics?["Device Utilization %"] as? Int {
        highest = max(highest ?? 0, utilization)
      }
    }
    return highest.map { ["percent": "\($0)"] } ?? [:]
  }

  private func memory() -> [String: String] {
    var statistics = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
    let status = withUnsafeMutablePointer(to: &statistics) { pointer in
      pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
      }
    }
    guard status == KERN_SUCCESS else { return [:] }
    let pageSize = UInt64(sysconf(_SC_PAGESIZE))
    // Active, wired and compressed pages: what Activity Monitor calls "Memory Used", less cached files.
    let used =
      (UInt64(statistics.active_count) + UInt64(statistics.wire_count) + UInt64(statistics.compressor_page_count))
      * pageSize
    let total = ProcessInfo.processInfo.physicalMemory
    return [
      "percent": WidgetFormat.percent(Double(used) / Double(total)),
      "used": WidgetFormat.bytes(used),
      "total": WidgetFormat.bytes(total),
    ]
  }

  private func network() -> [String: String] {
    var addresses: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&addresses) == 0, let first = addresses else { return [:] }
    defer { freeifaddrs(addresses) }
    var bytesIn: UInt64 = 0
    var bytesOut: UInt64 = 0
    for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
      let interface = pointer.pointee
      guard interface.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
        (interface.ifa_flags & UInt32(IFF_LOOPBACK)) == 0,
        let data = interface.ifa_data?.assumingMemoryBound(to: if_data.self)
      else { continue }
      bytesIn += UInt64(data.pointee.ifi_ibytes)
      bytesOut += UInt64(data.pointee.ifi_obytes)
    }
    let now = Date()
    defer { lastNetwork = (bytesIn, bytesOut, now) }
    guard let previous = lastNetwork else { return [:] }
    let elapsed = now.timeIntervalSince(previous.time)
    // The per-interface counters are 32-bit and wrap; a wrapped reading is skipped rather than shown as a spike.
    guard elapsed > 0, bytesIn >= previous.bytesIn, bytesOut >= previous.bytesOut else { return [:] }
    return [
      "down": WidgetFormat.rate(Double(bytesIn - previous.bytesIn) / elapsed),
      "up": WidgetFormat.rate(Double(bytesOut - previous.bytesOut) / elapsed),
    ]
  }

  private func disk() -> [String: String] {
    let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
    guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
      let free = values.volumeAvailableCapacityForImportantUsage, let total = values.volumeTotalCapacity, total > 0
    else { return [:] }
    return [
      "percent": WidgetFormat.percent(1 - Double(free) / Double(total)),
      "free": WidgetFormat.bytes(UInt64(max(free, 0))),
      "total": WidgetFormat.bytes(UInt64(total)),
    ]
  }

  private func batteryValues() -> [String: String] {
    var facts = SystemFacts()
    battery.fill(&facts)
    guard let percent = facts.batteryPercent else { return [:] }
    let state = facts.isCharging ? "Charging" : facts.onBattery ? "On battery" : "Plugged in"
    return ["percent": "\(percent)", "state": state]
  }

  private func nextEvent() async -> [String: String] {
    if EKEventStore.authorizationStatus(for: .event) == .notDetermined, !requestedCalendarAccess {
      requestedCalendarAccess = true
      _ = try? await eventStore.requestFullAccessToEvents()
    }
    guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [:] }
    let now = Date()
    let predicate = eventStore.predicateForEvents(
      withStart: now, end: now.addingTimeInterval(24 * 3600), calendars: nil)
    let upcoming = eventStore.events(matching: predicate)
      .filter { !$0.isAllDay && $0.startDate > now }
      .min { $0.startDate < $1.startDate }
    guard let event = upcoming else { return ["title": "No events", "time": "", "minutes": ""] }
    return [
      "title": event.title ?? "Event",
      "time": event.startDate.formatted(date: .omitted, time: .shortened),
      "minutes": "\(Int(event.startDate.timeIntervalSince(now) / 60))",
    ]
  }

  private func clock(timeZone identifier: String) -> [String: String] {
    var timeStyle = Date.FormatStyle(date: .omitted, time: .shortened)
    var dateStyle = Date.FormatStyle(date: .abbreviated, time: .omitted)
    if let zone = TimeZone(identifier: identifier) {
      timeStyle.timeZone = zone
      dateStyle.timeZone = zone
    }
    let now = Date()
    return ["time": now.formatted(timeStyle), "date": now.formatted(dateStyle)]
  }
}

/// Follows what Music and Spotify are playing through the distributed notifications they post.
/// No permission is needed and nothing is polled.
@MainActor
final class NowPlayingMonitor {
  private(set) var values: [String: String] = [:]
  private var observers: [NSObjectProtocol] = []

  func start() {
    guard observers.isEmpty else { return }
    for name in ["com.apple.Music.playerInfo", "com.spotify.client.PlaybackStateChanged"] {
      observers.append(
        DistributedNotificationCenter.default().addObserver(
          forName: Notification.Name(name), object: nil, queue: .main
        ) { [weak self] notification in
          let info = notification.userInfo
          let title = info?["Name"] as? String
          let artist = info?["Artist"] as? String
          let state = info?["Player State"] as? String
          MainActor.assumeIsolated {
            self?.values = [
              "title": title ?? "", "artist": artist ?? "", "state": state ?? "",
            ]
          }
        }
      )
    }
  }
}
