import Foundation

/// One connected display, as far as profile pairing and triggers care.
public struct DisplayDescriptor: Codable, Equatable, Hashable, Sendable {
  public var width: Int
  public var height: Int
  public var isBuiltIn: Bool

  public init(width: Int, height: Int, isBuiltIn: Bool) {
    self.width = width
    self.height = height
    self.isBuiltIn = isBuiltIn
  }
}

/// A display arrangement, order-independent: "the laptop plus the 2560×1440 monitor".
public struct DisplaySignature: Codable, Equatable, Hashable, Sendable {
  public var displays: [DisplayDescriptor]

  public init(_ displays: [DisplayDescriptor]) {
    self.displays = displays.sorted {
      ($0.isBuiltIn ? 0 : 1, $0.width, $0.height) < ($1.isBuiltIn ? 0 : 1, $1.width, $1.height)
    }
  }

  public var summary: String {
    displays.map { $0.isBuiltIn ? "Built-in" : "\($0.width)×\($0.height)" }.joined(separator: " + ")
  }
}

public enum BatteryCondition: Codable, Equatable, Hashable, Sendable {
  case onBattery
  case charging
  case below(percent: Int)
}

public enum WiFiCondition: Codable, Equatable, Hashable, Sendable {
  case connected(ssid: String)
  case notConnected(ssid: String)
  /// On a network that is not in the list of trusted ones: "public Wi-Fi".
  case untrusted(trusted: [String])
}

public struct Schedule: Codable, Equatable, Hashable, Sendable {
  /// Calendar weekdays, 1 = Sunday … 7 = Saturday.
  public var weekdays: Set<Int>
  /// Minutes after midnight. An end before the start means the window crosses midnight.
  public var startMinute: Int
  public var endMinute: Int

  public init(weekdays: Set<Int> = Set(2...6), startMinute: Int = 9 * 60, endMinute: Int = 18 * 60) {
    self.weekdays = weekdays
    self.startMinute = startMinute
    self.endMinute = endMinute
  }

  public func contains(weekday: Int, minute: Int) -> Bool {
    if startMinute <= endMinute {
      return weekdays.contains(weekday) && minute >= startMinute && minute < endMinute
    }
    // Crossing midnight: the early-morning part belongs to the window that began the day before.
    let previousWeekday = weekday == 1 ? 7 : weekday - 1
    return (weekdays.contains(weekday) && minute >= startMinute)
      || (weekdays.contains(previousWeekday) && minute < endMinute)
  }

  /// Minutes from `minute` to the next start or end boundary, for scheduling one re-evaluation.
  public func minutesUntilNextBoundary(from minute: Int) -> Int {
    let day = 24 * 60
    let candidates = [startMinute, endMinute].map { (($0 - minute) % day + day) % day }.map { $0 == 0 ? day : $0 }
    return candidates.min() ?? day
  }
}

public enum DisplayCondition: Codable, Equatable, Hashable, Sendable {
  case externalConnected
  case builtInOnly
  case matches(DisplaySignature)
}

public struct ScriptCondition: Codable, Equatable, Hashable, Sendable {
  /// Run through `/bin/sh -c`. The condition holds when the command exits with status 0.
  public var command: String
  public var interval: Double

  public init(command: String, interval: Double = 60) {
    self.command = command
    self.interval = interval
  }
}

public struct LocationCondition: Codable, Equatable, Hashable, Sendable {
  public var name: String
  public var latitude: Double
  public var longitude: Double
  public var radius: Double

  public init(name: String, latitude: Double, longitude: Double, radius: Double = 200) {
    self.name = name
    self.latitude = latitude
    self.longitude = longitude
    self.radius = radius
  }

  public var regionID: String { "\(name)|\(latitude)|\(longitude)|\(radius)" }
}

public enum Condition: Codable, Equatable, Hashable, Sendable {
  case battery(BatteryCondition)
  case wifi(WiFiCondition)
  case app(bundleID: String, frontmostOnly: Bool)
  case microphoneInUse
  case cameraInUse
  case focus
  case schedule(Schedule)
  case displays(DisplayCondition)
  case script(ScriptCondition)
  case location(LocationCondition)
}

public enum TriggerMatch: String, Codable, Sendable {
  case all
  case any
}

public enum TriggerAction: Codable, Equatable, Sendable {
  case show([MenuItemID])
  case hide([MenuItemID])
  case profile(UUID)
}

public struct Trigger: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var enabled: Bool
  public var match: TriggerMatch
  public var conditions: [Condition]
  public var actions: [TriggerAction]
  /// When true the trigger's effect lasts only while its conditions hold. When false the
  /// effect is applied once, on the moment the conditions start to hold, and then stays.
  public var revertOnExit: Bool

  public init(
    id: UUID = UUID(),
    name: String,
    enabled: Bool = true,
    match: TriggerMatch = .all,
    conditions: [Condition] = [],
    actions: [TriggerAction] = [],
    revertOnExit: Bool = true
  ) {
    self.id = id
    self.name = name
    self.enabled = enabled
    self.match = match
    self.conditions = conditions
    self.actions = actions
    self.revertOnExit = revertOnExit
  }
}

/// Everything the conditions look at, gathered at one moment.
public struct SystemFacts: Equatable, Sendable {
  public var onBattery = false
  public var isCharging = false
  public var batteryPercent: Int?
  /// `nil` when not on Wi-Fi or when the network name cannot be read (no Location permission).
  public var ssid: String?
  public var runningApps: Set<String> = []
  public var frontmostApp: String?
  public var microphoneInUse = false
  public var cameraInUse = false
  public var focusOn = false
  /// Calendar weekday (1 = Sunday) and minutes after midnight.
  public var weekday = 1
  public var minuteOfDay = 0
  public var displays: [DisplayDescriptor] = []
  /// Commands whose last run exited with status 0.
  public var passingScripts: Set<String> = []
  public var regionsInside: Set<String> = []

  public init() {}

  public var displaySignature: DisplaySignature { DisplaySignature(displays) }
}

extension Condition {
  public func isSatisfied(by facts: SystemFacts) -> Bool {
    switch self {
    case .battery(.onBattery): return facts.onBattery
    case .battery(.charging): return facts.isCharging
    case .battery(.below(let percent)): return facts.batteryPercent.map { $0 < percent } ?? false
    case .wifi(.connected(let ssid)): return facts.ssid == ssid
    case .wifi(.notConnected(let ssid)): return facts.ssid != ssid
    case .wifi(.untrusted(let trusted)): return facts.ssid.map { !trusted.contains($0) } ?? false
    case .app(let bundleID, let frontmostOnly):
      return frontmostOnly ? facts.frontmostApp == bundleID : facts.runningApps.contains(bundleID)
    case .microphoneInUse: return facts.microphoneInUse
    case .cameraInUse: return facts.cameraInUse
    case .focus: return facts.focusOn
    case .schedule(let schedule): return schedule.contains(weekday: facts.weekday, minute: facts.minuteOfDay)
    case .displays(.externalConnected): return facts.displays.contains { !$0.isBuiltIn }
    case .displays(.builtInOnly): return !facts.displays.isEmpty && facts.displays.allSatisfy(\.isBuiltIn)
    case .displays(.matches(let signature)): return facts.displaySignature == signature
    case .script(let script): return facts.passingScripts.contains(script.command)
    case .location(let location): return facts.regionsInside.contains(location.regionID)
    }
  }
}

extension Trigger {
  public func isActive(for facts: SystemFacts) -> Bool {
    guard enabled, !conditions.isEmpty else { return false }
    switch match {
    case .all: return conditions.allSatisfy { $0.isSatisfied(by: facts) }
    case .any: return conditions.contains { $0.isSatisfied(by: facts) }
    }
  }
}
