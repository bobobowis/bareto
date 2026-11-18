import AppKit

/// A machine-readable picture of the running app, used to verify behavior from the terminal
/// (`open bareto://diagnose` writes it next to the config; `Bareto --diagnose` prints it).
public struct DiagnosticsSnapshot: Codable, Equatable, Sendable {
  public struct Screen: Codable, Equatable, Sendable {
    public var frame: [Double]
    public var notchHeight: Double
    public var isMain: Bool
  }

  public var appVersion: String
  public var build: String
  public var bundleIdentifier: String
  public var bundlePath: String
  public var operatingSystem: String
  public var processIdentifier: Int32
  public var permissions: [String: Bool]
  public var hasRequiredPermissions: Bool
  public var launchAtLogin: Bool
  public var configPath: String
  public var schemaVersion: Int
  public var hasCompletedOnboarding: Bool
  public var statusItemFrame: [Double]?
  public var screens: [Screen]
  public var menuBar: MenuBar?

  public struct Item: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var x: Double
    public var width: Double
    public var onScreen: Bool
  }

  public struct MenuBar: Codable, Equatable, Sendable {
    public var strategy: String
    public var reveal: RevealState
    public var hiddenDividerLength: Double
    public var alwaysHiddenDividerLength: Double
    public var barCount: Int
    /// One line per display: its width, then each item as `owner/key@x+width`, `!` when overflowed.
    public var bars: [String] = []
    public var order: [String]
    public var shown: [Item]
    public var hidden: [Item]
    public var alwaysHidden: [Item]
    public var blocked: [String]
    public var shelfVisible: Bool
    /// One line per block of the Shelf: its title, then the items in it.
    public var shelfSections: [String]
    public var secondaryBarVisible: Bool
    public var secondaryBarFrame: [Double]?
    public var secondaryBarItems: [String]
    public var commandBarVisible: Bool
    public var commandBarResults: Int
    public var clipboardRunning: Bool
    public var clipboardEntries: Int
    public var activeTriggers: [String]
    public var effectiveProfile: String?
    public var facts: [String: String]
    public var runningFactSources: [String]
    public var styleKind: String
    public var overlayWindows: Int
    public var spacerItems: Int
    public var groupItems: Int
    public var systemSpacing: String
    public var widgets: [String: String]
    public var updatesConfigured: Bool
    public var license: String
    public var crashReports: Int
    public var lastRevealMilliseconds: Double?
  }
}

@MainActor
public enum Diagnostics {
  public static var outputURL: URL {
    FileConfigStore.defaultDirectory().appendingPathComponent("diagnostics.json")
  }

  public static func snapshot(
    model: AppModel,
    statusItemFrame: CGRect?,
    menuBar: DiagnosticsSnapshot.MenuBar? = nil
  ) -> DiagnosticsSnapshot {
    let info = Bundle.main.infoDictionary ?? [:]
    let permissions = Dictionary(
      uniqueKeysWithValues: Permission.allCases.map { ($0.rawValue, model.grantedPermissions.contains($0)) }
    )
    return DiagnosticsSnapshot(
      appVersion: info["CFBundleShortVersionString"] as? String ?? "dev",
      build: info["CFBundleVersion"] as? String ?? "0",
      bundleIdentifier: Bundle.main.bundleIdentifier ?? "none",
      bundlePath: Bundle.main.bundlePath,
      operatingSystem: ProcessInfo.processInfo.operatingSystemVersionString,
      processIdentifier: ProcessInfo.processInfo.processIdentifier,
      permissions: permissions,
      hasRequiredPermissions: model.hasRequiredPermissions,
      launchAtLogin: model.launchAtLogin,
      configPath: FileConfigStore.defaultDirectory().appendingPathComponent("config.json").path,
      schemaVersion: model.config.schemaVersion,
      hasCompletedOnboarding: model.config.hasCompletedOnboarding,
      statusItemFrame: statusItemFrame.map(array),
      screens: NSScreen.screens.map {
        DiagnosticsSnapshot.Screen(
          frame: array($0.frame),
          notchHeight: $0.safeAreaInsets.top,
          isMain: $0 == NSScreen.main
        )
      },
      menuBar: menuBar
    )
  }

  /// Dumps the raw accessibility trees the menu bar is read from, for working out how a new
  /// macOS version lays them out. Written next to the diagnostics file.
  public static func writeAccessibilityDump(environment: AppEnvironment) {
    struct Dump: Codable {
      var agent: AXSnapshot?
      var extras: [String: AXSnapshot]
    }
    let apps = environment.runningApps.apps()
    var dump = Dump(agent: nil, extras: [:])
    if let agent = apps.first(where: { $0.bundleID == MenuBarTreeParser.agentBundleID }) {
      dump.agent = environment.accessibility.snapshot(pid: agent.pid, root: .application, maxDepth: 4)
    }
    for app in apps {
      if let extras = environment.accessibility.snapshot(pid: app.pid, root: .extrasMenuBar, maxDepth: 2) {
        dump.extras["\(app.bundleID) (\(app.pid))"] = extras
      }
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let url = outputURL.deletingLastPathComponent().appendingPathComponent("ax-dump.json")
    do {
      try encoder.encode(dump).write(to: url, options: .atomic)
    } catch {
      Log.app.error("Accessibility dump failed: \(String(describing: error))")
    }
  }

  public static func json(_ snapshot: DiagnosticsSnapshot) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    guard let data = try? encoder.encode(snapshot) else { return "{}" }
    return String(decoding: data, as: UTF8.self)
  }

  public static func write(_ snapshot: DiagnosticsSnapshot) {
    do {
      try FileManager.default.createDirectory(
        at: outputURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      try Data(json(snapshot).utf8).write(to: outputURL, options: .atomic)
    } catch {
      Log.app.error("Diagnostics write failed: \(String(describing: error))")
    }
  }

  /// Renders each of Bareto's visible windows to a PNG by drawing its view tree, which needs
  /// no Screen Recording permission. System materials and Liquid Glass do not draw this way,
  /// so the pictures show layout and content, not the final look.
  /// Captures the top strip of every display, so the real menu bar can be checked from a terminal.
  public static func writeBarCaptures(height: CGFloat) async {
    let directory = outputURL.deletingLastPathComponent().appendingPathComponent("snapshots", isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let capture = SystemScreenRegionCapture()
    for (index, display) in NSScreen.screens.map({ BarScreens.flip($0.frame) }).enumerated() {
      let strip = CGRect(x: display.minX, y: display.minY, width: display.width, height: height)
      guard let image = await capture.capture(strip) else { continue }
      let bitmap = NSBitmapImageRep(cgImage: image)
      guard let png = bitmap.representation(using: .png, properties: [:]) else { continue }
      try? png.write(to: directory.appendingPathComponent("bar-\(index).png"), options: .atomic)
    }
  }

  /// Captures the top strip of every display several times in a row, to see an animation.
  public static func writeBarSequence(frames: Int) async {
    let directory = outputURL.deletingLastPathComponent().appendingPathComponent("sequence", isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let capture = SystemScreenRegionCapture()
    let displays = NSScreen.screens.map { BarScreens.flip($0.frame) }
    let started = Date()
    for frame in 0..<frames {
      for (index, display) in displays.enumerated() {
        let strip = CGRect(x: display.minX, y: display.minY, width: display.width, height: 30)
        guard let image = await capture.capture(strip),
          let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { continue }
        let stamp = Int(Date().timeIntervalSince(started) * 1000)
        let name = String(format: "d%d-%03d-%05dms.png", index, frame, stamp)
        try? png.write(to: directory.appendingPathComponent(name), options: .atomic)
      }
    }
  }

  public static func writeWindowSnapshots() {
    let directory = outputURL.deletingLastPathComponent().appendingPathComponent("snapshots", isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for (index, window) in NSApp.windows.enumerated() where window.isVisible {
      guard let view = window.contentView, view.bounds.width > 1, view.bounds.height > 1,
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
      else { continue }
      view.cacheDisplay(in: view.bounds, to: bitmap)
      guard let png = bitmap.representation(using: .png, properties: [:]) else { continue }
      let label = window.title.isEmpty ? (window.accessibilityLabel() ?? "window") : window.title
      let name = label.replacingOccurrences(of: " ", with: "-").lowercased()
      // Status items have windows too; they are tiny and all share one empty title.
      let file = view.bounds.width < 80 ? "\(name)-\(index).png" : "\(name).png"
      try? png.write(to: directory.appendingPathComponent(file), options: .atomic)
      if view.bounds.width >= 80 {
        // Where each view really sits, for layout faults a picture alone cannot explain.
        var lines = ["window \(window.frame) contentLayoutRect \(window.contentLayoutRect)"]
        func walk(_ view: NSView, _ depth: Int) {
          guard depth < 9 else { return }
          let kind = String(String(describing: type(of: view)).prefix(60))
          lines.append(
            String(repeating: "  ", count: depth) + "\(kind) frame=\(view.frame) bounds.origin=\(view.bounds.origin)")
          for child in view.subviews.prefix(12) { walk(child, depth + 1) }
        }
        walk(view, 0)
        try? lines.joined(separator: "\n").write(
          to: directory.appendingPathComponent("\(name).frames.txt"), atomically: true, encoding: .utf8)
      }
    }
  }

  public static func describe(_ facts: SystemFacts) -> [String: String] {
    [
      "onBattery": "\(facts.onBattery)",
      "isCharging": "\(facts.isCharging)",
      "batteryPercent": facts.batteryPercent.map(String.init) ?? "unknown",
      "ssid": facts.ssid == nil ? "unreadable or off" : "readable",
      "frontmostApp": facts.frontmostApp ?? "none",
      "runningApps": "\(facts.runningApps.count)",
      "microphoneInUse": "\(facts.microphoneInUse)",
      "cameraInUse": "\(facts.cameraInUse)",
      "focusOn": "\(facts.focusOn)",
      "weekday": "\(facts.weekday)",
      "minuteOfDay": "\(facts.minuteOfDay)",
      "displays": facts.displaySignature.summary,
      "passingScripts": "\(facts.passingScripts.count)",
    ]
  }

  private static func array(_ rect: CGRect) -> [Double] {
    [rect.origin.x, rect.origin.y, rect.size.width, rect.size.height]
  }
}
