import Foundation

public enum BuiltinSource: String, Codable, CaseIterable, Sendable {
  case cpu
  case gpu
  case memory
  case network
  case disk
  case battery
  case nowPlaying
  case focus
  case nextEvent
  case clock

  public var title: String {
    switch self {
    case .cpu: "CPU"
    case .gpu: "GPU"
    case .memory: "Memory"
    case .network: "Network"
    case .disk: "Disk"
    case .battery: "Battery"
    case .nowPlaying: "Now Playing"
    case .focus: "Focus"
    case .nextEvent: "Next Calendar Event"
    case .clock: "Clock"
    }
  }

  /// The values this source provides, usable in a template as `{name}`.
  public var tokens: [String] {
    switch self {
    case .cpu, .gpu: ["percent"]
    case .memory: ["percent", "used", "total"]
    case .network: ["down", "up"]
    case .disk: ["percent", "free", "total"]
    case .battery: ["percent", "state"]
    case .nowPlaying: ["title", "artist", "state"]
    case .focus: ["state"]
    case .nextEvent: ["title", "time", "minutes"]
    case .clock: ["time", "date"]
    }
  }

  public var defaultTemplate: String {
    switch self {
    case .cpu, .gpu, .battery: "{percent}%"
    case .memory: "{used} / {total}"
    case .network: "↓{down} ↑{up}"
    case .disk: "{free} free"
    case .nowPlaying: "{title} – {artist}"
    case .focus: "{state}"
    case .nextEvent: "{time} {title}"
    case .clock: "{time}"
    }
  }

  public var defaultSymbol: String {
    switch self {
    case .cpu: "cpu"
    case .gpu: "square.stack.3d.down.right"
    case .memory: "memorychip"
    case .network: "network"
    case .disk: "internaldrive"
    case .battery: "battery.75percent"
    case .nowPlaying: "music.note"
    case .focus: "moon"
    case .nextEvent: "calendar"
    case .clock: "clock"
    }
  }

  /// The token that drives a sparkline or ring, for sources that have one.
  public var gaugeToken: String? {
    switch self {
    case .cpu, .gpu, .memory, .disk, .battery: "percent"
    default: nil
    }
  }

  public var defaultRefresh: Double {
    switch self {
    case .cpu, .gpu, .memory, .network: 2
    case .clock: 1
    case .disk, .battery, .nextEvent: 60
    // Event-driven sources still refresh now and then as a safety net.
    case .nowPlaying, .focus: 30
    }
  }
}

public enum WidgetSource: Codable, Equatable, Sendable {
  /// `option` is source-specific: a time zone identifier for the clock, for example.
  case builtin(BuiltinSource, option: String)
  /// A shell command; its first output line is available as `{output}`.
  case script(command: String)

  public var tokens: [String] {
    switch self {
    case .builtin(let source, _): source.tokens
    case .script: ["output"]
    }
  }
}

public enum WidgetDisplay: String, Codable, CaseIterable, Sendable {
  case text
  case sparkline
  case ring
}

public enum WidgetAction: Codable, Equatable, Sendable {
  case none
  case openApp(bundleID: String)
  case openURL(String)
  case runScript(command: String)
  case runShortcut(name: String)
  /// Runs a command and shows its output as a menu, in the xbar/SwiftBar line format.
  case scriptMenu(command: String)
}

public struct Widget: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var source: WidgetSource
  public var template: String
  public var symbol: String
  public var refresh: Double
  public var display: WidgetDisplay
  public var clickAction: WidgetAction

  public static let minimumRefresh = 1.0

  public init(
    id: UUID = UUID(),
    name: String,
    source: WidgetSource,
    template: String,
    symbol: String = "",
    refresh: Double = 5,
    display: WidgetDisplay = .text,
    clickAction: WidgetAction = .none
  ) {
    self.id = id
    self.name = name
    self.source = source
    self.template = template
    self.symbol = symbol
    self.refresh = refresh
    self.display = display
    self.clickAction = clickAction
  }

  public init(builtin source: BuiltinSource) {
    self.init(
      name: source.title,
      source: .builtin(source, option: ""),
      template: source.defaultTemplate,
      symbol: source.defaultSymbol,
      refresh: source.defaultRefresh
    )
  }

  public var gaugeToken: String? {
    if case .builtin(let source, _) = source { return source.gaugeToken }
    return "output"
  }
}

public enum WidgetTemplate {
  public static let missing = "–"

  /// Replaces each `{token}` with its value. A token with no value shows a dash, so a widget
  /// whose source is not ready never shows raw braces. `{{` and `}}` are literal braces.
  public static func render(_ template: String, values: [String: String]) -> String {
    var output = ""
    var index = template.startIndex
    while index < template.endIndex {
      let character = template[index]
      let next = template.index(after: index)
      if character == "{" || character == "}" {
        if next < template.endIndex, template[next] == character {
          output.append(character)
          index = template.index(after: next)
          continue
        }
      }
      if character == "{", let close = template[next...].firstIndex(of: "}") {
        let name = template[next..<close].trimmingCharacters(in: .whitespaces)
        if !name.isEmpty, !name.contains("{") {
          output += values[name] ?? missing
          index = template.index(after: close)
          continue
        }
      }
      output.append(character)
      index = next
    }
    return output
  }

  public static func tokens(in template: String) -> [String] {
    var found: [String] = []
    var remainder = template[...]
    while let open = remainder.firstIndex(of: "{") {
      let after = remainder.index(after: open)
      guard let close = remainder[after...].firstIndex(of: "}") else { break }
      let name = remainder[after..<close].trimmingCharacters(in: .whitespaces)
      if !name.isEmpty, !name.contains("{"), !found.contains(name) { found.append(name) }
      remainder = remainder[remainder.index(after: close)...]
    }
    return found
  }
}

/// One line of a script-built menu.
public struct ScriptMenuEntry: Equatable, Sendable {
  public enum Action: Equatable, Sendable {
    case none
    case open(String)
    case shell(String)
  }

  public var title: String
  public var action: Action
  public var isSeparator: Bool

  public static let separator = ScriptMenuEntry(title: "", action: .none, isSeparator: true)
}

public struct ScriptMenuOutput: Equatable, Sendable {
  /// Shown in the menu bar.
  public var title: String
  public var entries: [ScriptMenuEntry]
}

public enum ScriptMenuParser {
  /// Parses the xbar/SwiftBar convention: lines before the first `---` are the bar title
  /// (the first one is used), lines after are menu entries, `---` is a separator, and
  /// `Title | href=…` or `Title | shell=…` attach an action.
  public static func parse(_ output: String) -> ScriptMenuOutput {
    var title: String?
    var entries: [ScriptMenuEntry] = []
    var inMenu = false
    for rawLine in output.split(whereSeparator: \.isNewline) {
      let line = rawLine.trimmingCharacters(in: .whitespaces)
      if line == "---" {
        if inMenu { entries.append(.separator) }
        inMenu = true
        continue
      }
      guard !line.isEmpty else { continue }
      let entry = parseLine(line)
      if inMenu {
        entries.append(entry)
      } else if title == nil {
        title = entry.title
      }
    }
    return ScriptMenuOutput(title: title ?? "", entries: entries)
  }

  private static func parseLine(_ line: String) -> ScriptMenuEntry {
    guard let bar = line.range(of: " | ") else {
      return ScriptMenuEntry(title: line, action: .none, isSeparator: false)
    }
    let title = String(line[..<bar.lowerBound]).trimmingCharacters(in: .whitespaces)
    var action = ScriptMenuEntry.Action.none
    for parameter in parameters(String(line[bar.upperBound...])) {
      switch parameter.key {
      case "href": action = .open(parameter.value)
      case "shell", "bash": action = .shell(parameter.value)
      default: break
      }
    }
    return ScriptMenuEntry(title: title, action: action, isSeparator: false)
  }

  /// Splits `key=value key2="quoted value"`.
  private static func parameters(_ text: String) -> [(key: String, value: String)] {
    var result: [(String, String)] = []
    var remainder = text[...]
    while let equals = remainder.firstIndex(of: "=") {
      let key = remainder[..<equals].trimmingCharacters(in: .whitespaces)
      var rest = remainder[remainder.index(after: equals)...]
      let value: Substring
      if rest.first == "\"", let close = rest.dropFirst().firstIndex(of: "\"") {
        value = rest[rest.index(after: rest.startIndex)..<close]
        rest = rest[rest.index(after: close)...]
      } else {
        let end = rest.firstIndex(of: " ") ?? rest.endIndex
        value = rest[..<end]
        rest = rest[end...]
      }
      if !key.isEmpty { result.append((key, String(value))) }
      remainder = rest
    }
    return result
  }
}

public enum WidgetFormat {
  public static func bytes(_ count: UInt64) -> String {
    let units = ["B", "KB", "MB", "GB", "TB"]
    var value = Double(count)
    var unit = 0
    while value >= 1024, unit < units.count - 1 {
      value /= 1024
      unit += 1
    }
    return unit == 0 ? "\(Int(value)) B" : String(format: value >= 100 ? "%.0f %@" : "%.1f %@", value, units[unit])
  }

  public static func rate(_ bytesPerSecond: Double) -> String { bytes(UInt64(max(bytesPerSecond, 0))) + "/s" }

  public static func percent(_ fraction: Double) -> String { "\(Int((min(max(fraction, 0), 1) * 100).rounded()))" }
}
