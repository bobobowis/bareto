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
  public var extra: [String: String]
}

@MainActor
public enum Diagnostics {
  public static var outputURL: URL {
    FileConfigStore.defaultDirectory().appendingPathComponent("diagnostics.json")
  }

  public static func snapshot(
    model: AppModel,
    statusItemFrame: CGRect?,
    extra: [String: String] = [:]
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
      extra: extra
    )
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

  private static func array(_ rect: CGRect) -> [Double] {
    [rect.origin.x, rect.origin.y, rect.size.width, rect.size.height]
  }
}
