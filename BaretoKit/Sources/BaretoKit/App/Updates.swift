import Foundation
import MetricKit
import Sparkle

/// App updates through Sparkle. A build only checks for updates when it carries both a feed
/// address and the public key that update signatures are checked against; `make release`
/// writes them into Info.plist. Development builds carry neither and never contact a server.
@MainActor
public final class UpdateController: ObservableObject {
  private let controller: SPUStandardUpdaterController?

  public init(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) {
    controller =
      Self.isConfigured(info)
      ? SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil) : nil
  }

  public static func isConfigured(_ info: [String: Any]) -> Bool {
    guard let feed = info["SUFeedURL"] as? String, let key = info["SUPublicEDKey"] as? String else { return false }
    return URL(string: feed)?.scheme == "https" && !key.isEmpty
  }

  public var isAvailable: Bool { controller != nil }

  public var automaticallyChecks: Bool {
    get { controller?.updater.automaticallyChecksForUpdates ?? false }
    set {
      objectWillChange.send()
      controller?.updater.automaticallyChecksForUpdates = newValue
    }
  }

  public func checkForUpdates() { controller?.checkForUpdates(nil) }
}

/// Keeps crash and hang reports on this Mac. MetricKit hands the previous run's diagnostics to
/// the app at its next launch; they are written to a folder the user can open and are never
/// sent anywhere.
public final class CrashReports: NSObject, MXMetricManagerSubscriber, Sendable {
  public static let shared = CrashReports()

  public static var directory: URL {
    let logs =
      FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
    return logs.appendingPathComponent("Logs/Bareto", isDirectory: true)
  }

  public func start() { MXMetricManager.shared.add(self) }

  public func didReceive(_ payloads: [MXDiagnosticPayload]) {
    for payload in payloads { Self.store(payload.jsonRepresentation(), stamp: payload.timeStampEnd) }
  }

  static func store(_ json: Data, stamp: Date, directory: URL = CrashReports.directory) {
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let name = "diagnostic-\(Int(stamp.timeIntervalSince1970)).json"
    try? json.write(to: directory.appendingPathComponent(name), options: .atomic)
  }

  public static func count(in directory: URL = CrashReports.directory) -> Int {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    return names.filter { $0.hasPrefix("diagnostic-") }.count
  }
}
