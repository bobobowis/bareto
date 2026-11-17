import ServiceManagement

@MainActor
public protocol LoginItemControlling: AnyObject {
  var isEnabled: Bool { get }
  func setEnabled(_ enabled: Bool) throws
}

public final class SystemLoginItem: LoginItemControlling {
  public init() {}

  public var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

  public func setEnabled(_ enabled: Bool) throws {
    if enabled {
      try SMAppService.mainApp.register()
    } else {
      try SMAppService.mainApp.unregister()
    }
  }
}

public final class FakeLoginItem: LoginItemControlling {
  public var isEnabled: Bool
  public var failure: Error?

  public init(isEnabled: Bool = false) { self.isEnabled = isEnabled }

  public func setEnabled(_ enabled: Bool) throws {
    if let failure { throw failure }
    isEnabled = enabled
  }
}
