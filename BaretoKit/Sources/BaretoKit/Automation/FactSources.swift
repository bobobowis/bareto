import AppKit
import CoreAudio
import CoreLocation
import CoreMediaIO
import CoreWLAN
import IOKit.ps
import notify

/// The kinds of system state a condition can depend on. Each kind has one source, started only
/// while an enabled trigger needs it.
public enum FactKind: Hashable, Sendable, CaseIterable {
  case battery
  case wifi
  case apps
  case microphone
  case camera
  case schedule
  case displays
  case script
  case location
  case focus
}

extension Condition {
  public var factKind: FactKind {
    switch self {
    case .battery: .battery
    case .wifi: .wifi
    case .app: .apps
    case .microphoneInUse: .microphone
    case .cameraInUse: .camera
    case .focus: .focus
    case .schedule: .schedule
    case .displays: .displays
    case .script: .script
    case .location: .location
    }
  }
}

/// One live input to the trigger engine. Sources are event-driven: `onChange` fires when the
/// system reports a change, and `fill` reads the current value on demand.
@MainActor
public protocol FactSource: AnyObject {
  func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void)
  func stop()
  func fill(_ facts: inout SystemFacts)
}

public final class BatteryFactSource: FactSource {
  private var tokens: [Int32] = []

  public init() {}

  public func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    guard tokens.isEmpty else { return }
    // Darwin notifications posted by the power management daemon: source changed, percent changed.
    for name in ["com.apple.system.powersources.source", "com.apple.system.powersources.percent"] {
      var token: Int32 = 0
      let status = notify_register_dispatch(name, &token, .main) { _ in
        MainActor.assumeIsolated { onChange() }
      }
      if status == NOTIFY_STATUS_OK { tokens.append(token) }
    }
  }

  public func stop() {
    tokens.forEach { notify_cancel($0) }
    tokens.removeAll()
  }

  public func fill(_ facts: inout SystemFacts) {
    guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
    else { return }
    for source in sources {
      guard let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
        info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
      else { continue }
      facts.onBattery = info[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
      facts.isCharging = info[kIOPSIsChargingKey] as? Bool ?? false
      if let current = info[kIOPSCurrentCapacityKey] as? Int, let max = info[kIOPSMaxCapacityKey] as? Int, max > 0 {
        facts.batteryPercent = current * 100 / max
      }
    }
  }
}

public final class WiFiFactSource: NSObject, FactSource, CWEventDelegate {
  private let client = CWWiFiClient.shared()
  private var onChange: (@MainActor () -> Void)?

  public func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    self.onChange = onChange
    client.delegate = self
    try? client.startMonitoringEvent(with: .ssidDidChange)
    try? client.startMonitoringEvent(with: .linkDidChange)
  }

  public func stop() {
    try? client.stopMonitoringAllEvents()
    onChange = nil
  }

  /// Since macOS 14 the network name is only readable with the Location permission; without
  /// it this stays nil and Wi-Fi conditions that need a name simply do not hold.
  public func fill(_ facts: inout SystemFacts) { facts.ssid = client.interface()?.ssid() }

  nonisolated public func ssidDidChangeForWiFiInterface(withName interfaceName: String) { changed() }

  nonisolated public func linkDidChangeForWiFiInterface(withName interfaceName: String) { changed() }

  nonisolated private func changed() {
    Task { @MainActor in self.onChange?() }
  }
}

public final class AppsFactSource: FactSource {
  private var observers: [NSObjectProtocol] = []

  public init() {}

  public func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    guard observers.isEmpty else { return }
    let names = [
      NSWorkspace.didLaunchApplicationNotification,
      NSWorkspace.didTerminateApplicationNotification,
      NSWorkspace.didActivateApplicationNotification,
    ]
    for name in names {
      observers.append(
        NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
          MainActor.assumeIsolated { onChange() }
        }
      )
    }
  }

  public func stop() {
    observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
    observers.removeAll()
  }

  public func fill(_ facts: inout SystemFacts) {
    facts.runningApps = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    facts.frontmostApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
  }
}

/// "Is any app capturing from the default microphone?", through Core Audio's device properties.
public final class MicrophoneFactSource: FactSource {
  private var device: AudioObjectID = 0
  private var deviceListener: AudioObjectPropertyListenerBlock?
  private var defaultListener: AudioObjectPropertyListenerBlock?
  private var onChange: (@MainActor () -> Void)?

  private static var runningAddress = AudioObjectPropertyAddress(
    mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
    mScope: kAudioObjectPropertyScopeGlobal,
    mElement: kAudioObjectPropertyElementMain
  )
  private static var defaultInputAddress = AudioObjectPropertyAddress(
    mSelector: kAudioHardwarePropertyDefaultInputDevice,
    mScope: kAudioObjectPropertyScopeGlobal,
    mElement: kAudioObjectPropertyElementMain
  )

  public init() {}

  public func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    guard defaultListener == nil else { return }
    self.onChange = onChange
    let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
      MainActor.assumeIsolated {
        self?.attachToDefaultDevice()
        onChange()
      }
    }
    defaultListener = listener
    var address = Self.defaultInputAddress
    AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
    attachToDefaultDevice()
  }

  public func stop() {
    detachFromDevice()
    if let defaultListener {
      var address = Self.defaultInputAddress
      AudioObjectRemovePropertyListenerBlock(
        AudioObjectID(kAudioObjectSystemObject), &address, .main, defaultListener)
    }
    defaultListener = nil
    onChange = nil
  }

  public func fill(_ facts: inout SystemFacts) {
    let target = device != 0 ? device : Self.defaultInputDevice()
    guard target != 0 else { return }
    var running: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    var address = Self.runningAddress
    if AudioObjectGetPropertyData(target, &address, 0, nil, &size, &running) == noErr {
      facts.microphoneInUse = running != 0
    }
  }

  private func attachToDefaultDevice() {
    detachFromDevice()
    device = Self.defaultInputDevice()
    guard device != 0, let onChange else { return }
    let listener: AudioObjectPropertyListenerBlock = { _, _ in
      MainActor.assumeIsolated { onChange() }
    }
    deviceListener = listener
    var address = Self.runningAddress
    AudioObjectAddPropertyListenerBlock(device, &address, .main, listener)
  }

  private func detachFromDevice() {
    if device != 0, let deviceListener {
      var address = Self.runningAddress
      AudioObjectRemovePropertyListenerBlock(device, &address, .main, deviceListener)
    }
    deviceListener = nil
    device = 0
  }

  private static func defaultInputDevice() -> AudioObjectID {
    var device: AudioObjectID = 0
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    var address = defaultInputAddress
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
    return device
  }
}

/// "Is any camera streaming?", through Core Media I/O's device properties.
public final class CameraFactSource: FactSource {
  private var listeners: [(device: CMIOObjectID, block: CMIOObjectPropertyListenerBlock)] = []

  private static var runningAddress = CMIOObjectPropertyAddress(
    mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
    mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
    mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard)
  )

  public init() {}

  public func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    guard listeners.isEmpty else { return }
    for device in Self.devices() {
      let block: CMIOObjectPropertyListenerBlock = { _, _ in
        MainActor.assumeIsolated { onChange() }
      }
      var address = Self.runningAddress
      if CMIOObjectAddPropertyListenerBlock(device, &address, .main, block) == noErr {
        listeners.append((device, block))
      }
    }
  }

  public func stop() {
    for listener in listeners {
      var address = Self.runningAddress
      CMIOObjectRemovePropertyListenerBlock(listener.device, &address, .main, listener.block)
    }
    listeners.removeAll()
  }

  public func fill(_ facts: inout SystemFacts) {
    facts.cameraInUse = Self.devices().contains { device in
      var running: UInt32 = 0
      var used: UInt32 = 0
      var address = Self.runningAddress
      let size = UInt32(MemoryLayout<UInt32>.size)
      return CMIOObjectGetPropertyData(device, &address, 0, nil, size, &used, &running) == noErr && running != 0
    }
  }

  private static func devices() -> [CMIOObjectID] {
    var address = CMIOObjectPropertyAddress(
      mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
      mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
      mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
    )
    var size: UInt32 = 0
    guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, &size) == noErr,
      size > 0
    else { return [] }
    var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
    var used: UInt32 = 0
    guard
      CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, size, &used, &devices)
        == noErr
    else { return [] }
    return devices
  }
}

/// Re-evaluates at each schedule boundary with a single one-shot timer, never a ticking one.
public final class ScheduleFactSource: FactSource {
  private var timer: Timer?
  private let now: () -> Date

  public init(now: @escaping () -> Date = Date.init) { self.now = now }

  public func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    timer?.invalidate()
    let schedules = conditions.compactMap { condition -> Schedule? in
      if case .schedule(let schedule) = condition { return schedule }
      return nil
    }
    let (_, minute) = Self.weekdayAndMinute(now())
    guard let minutes = schedules.map({ $0.minutesUntilNextBoundary(from: minute) }).min() else { return }
    let seconds = Calendar.current.component(.second, from: now())
    // One second past the boundary, so the minute has certainly turned when the facts are read.
    let delay = TimeInterval(minutes * 60 - seconds + 1)
    timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
      Task { @MainActor in
        onChange()
        self?.start(watching: conditions, onChange: onChange)
      }
    }
  }

  public func stop() {
    timer?.invalidate()
    timer = nil
  }

  public func fill(_ facts: inout SystemFacts) {
    (facts.weekday, facts.minuteOfDay) = Self.weekdayAndMinute(now())
  }

  nonisolated static func weekdayAndMinute(_ date: Date, calendar: Calendar = .current) -> (Int, Int) {
    let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
    return (parts.weekday ?? 1, (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
  }
}

public final class DisplayFactSource: FactSource {
  private var observer: NSObjectProtocol?

  public init() {}

  public func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    guard observer == nil else { return }
    observer = NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification,
      object: nil,
      queue: .main
    ) { _ in
      MainActor.assumeIsolated { onChange() }
    }
  }

  public func stop() {
    if let observer { NotificationCenter.default.removeObserver(observer) }
    observer = nil
  }

  public func fill(_ facts: inout SystemFacts) { facts.displays = Self.current() }

  public static func current() -> [DisplayDescriptor] {
    NSScreen.screens.map { screen in
      let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
      let isBuiltIn = number.map { CGDisplayIsBuiltin($0.uint32Value) != 0 } ?? false
      return DisplayDescriptor(width: Int(screen.frame.width), height: Int(screen.frame.height), isBuiltIn: isBuiltIn)
    }
  }
}

/// Runs each watched command on its own interval and remembers which ones last exited with 0.
public final class ScriptFactSource: FactSource {
  private var timers: [Timer] = []
  private var passing: Set<String> = []
  public static let minimumInterval: TimeInterval = 5

  public init() {}

  public func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    stop()
    var seen = Set<String>()
    for case .script(let script) in conditions where seen.insert(script.command).inserted {
      let run = { [weak self] in
        Task { @MainActor in
          let passed = await ScriptRunner.run(script.command).exitCode == 0
          guard let self else { return }
          let changed = passed != self.passing.contains(script.command)
          if passed { self.passing.insert(script.command) } else { self.passing.remove(script.command) }
          if changed { onChange() }
        }
      }
      _ = run()
      let interval = max(script.interval, Self.minimumInterval)
      let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in _ = run() }
      timer.tolerance = interval / 10
      timers.append(timer)
    }
  }

  public func stop() {
    timers.forEach { $0.invalidate() }
    timers.removeAll()
    passing.removeAll()
  }

  public func fill(_ facts: inout SystemFacts) { facts.passingScripts = passing }
}

public final class LocationFactSource: NSObject, FactSource, CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private var inside: Set<String> = []
  private var onChange: (@MainActor () -> Void)?

  public func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    stop()
    self.onChange = onChange
    manager.delegate = self
    manager.requestWhenInUseAuthorization()
    for case .location(let location) in conditions {
      let region = CLCircularRegion(
        center: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude),
        radius: location.radius,
        identifier: location.regionID
      )
      manager.startMonitoring(for: region)
      manager.requestState(for: region)
    }
  }

  public func stop() {
    manager.monitoredRegions.forEach(manager.stopMonitoring(for:))
    inside.removeAll()
    onChange = nil
  }

  public func fill(_ facts: inout SystemFacts) { facts.regionsInside = inside }

  nonisolated public func locationManager(
    _ manager: CLLocationManager,
    didDetermineState state: CLRegionState,
    for region: CLRegion
  ) {
    let identifier = region.identifier
    Task { @MainActor in
      let wasInside = self.inside.contains(identifier)
      if state == .inside { self.inside.insert(identifier) } else { self.inside.remove(identifier) }
      if wasInside != (state == .inside) { self.onChange?() }
    }
  }
}

/// Focus has no public API for reading the active mode, so it is reported to Bareto from outside:
/// a Shortcuts automation ("when Focus turns on") runs the Set Focus State action or opens
/// `bareto://focus?on=1`.
public final class FocusFactSource: FactSource {
  public private(set) var isOn = false
  private var onChange: (@MainActor () -> Void)?

  public init() {}

  public func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    self.onChange = onChange
  }

  public func stop() { onChange = nil }

  public func fill(_ facts: inout SystemFacts) { facts.focusOn = isOn }

  public func set(_ on: Bool) {
    guard on != isOn else { return }
    isOn = on
    onChange?()
  }
}
