import AppKit
import Darwin

public struct RunningAppInfo: Equatable, Sendable {
  public var pid: Int32
  public var bundleID: String
  public var name: String

  public init(pid: Int32, bundleID: String, name: String) {
    self.pid = pid
    self.bundleID = bundleID
    self.name = name
  }
}

@MainActor
public protocol RunningAppsProviding: AnyObject {
  func apps() -> [RunningAppInfo]
  func info(pid: Int32) -> RunningAppInfo?
}

public final class SystemRunningApps: RunningAppsProviding {
  public init() {}

  public func apps() -> [RunningAppInfo] {
    NSWorkspace.shared.runningApplications.compactMap(info(for:))
  }

  public func info(pid: Int32) -> RunningAppInfo? {
    if let application = NSRunningApplication(processIdentifier: pid), let info = info(for: application) {
      return info
    }
    // Helper processes that own status items are not always registered as applications.
    var buffer = [CChar](repeating: 0, count: 256)
    guard proc_name(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
    let name = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    return RunningAppInfo(pid: pid, bundleID: "process.\(name)", name: name)
  }

  private func info(for application: NSRunningApplication) -> RunningAppInfo? {
    guard application.processIdentifier > 0 else { return nil }
    let name = application.localizedName ?? application.bundleIdentifier ?? "pid \(application.processIdentifier)"
    return RunningAppInfo(
      pid: application.processIdentifier,
      bundleID: application.bundleIdentifier ?? "process.\(name)",
      name: name
    )
  }
}

public final class FakeRunningApps: RunningAppsProviding {
  public var running: [RunningAppInfo]

  public init(_ running: [RunningAppInfo] = []) { self.running = running }

  public func apps() -> [RunningAppInfo] { running }

  public func info(pid: Int32) -> RunningAppInfo? { running.first { $0.pid == pid } }
}
