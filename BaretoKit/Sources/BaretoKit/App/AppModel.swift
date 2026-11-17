import AppKit
import Combine

@MainActor
public struct AppEnvironment {
  public var configStore: any ConfigPersisting
  public var permissions: any PermissionsProviding
  public var loginItem: any LoginItemControlling
  public var accessibility: any AccessibilityReading
  public var runningApps: any RunningAppsProviding

  public init(
    configStore: any ConfigPersisting,
    permissions: any PermissionsProviding,
    loginItem: any LoginItemControlling,
    accessibility: any AccessibilityReading = FakeAccessibility(),
    runningApps: any RunningAppsProviding = FakeRunningApps()
  ) {
    self.configStore = configStore
    self.permissions = permissions
    self.loginItem = loginItem
    self.accessibility = accessibility
    self.runningApps = runningApps
  }

  public static func live() -> AppEnvironment {
    AppEnvironment(
      configStore: FileConfigStore(directory: FileConfigStore.defaultDirectory()),
      permissions: SystemPermissions(),
      loginItem: SystemLoginItem(),
      accessibility: SystemAccessibility(),
      runningApps: SystemRunningApps()
    )
  }
}

@MainActor
public final class AppModel: ObservableObject {
  @Published public var config: AppConfig {
    didSet {
      guard config != oldValue else { return }
      persist()
    }
  }
  @Published public private(set) var grantedPermissions: Set<Permission> = []
  @Published public private(set) var launchAtLogin = false
  @Published public var lastError: String?

  public let environment: AppEnvironment
  private var permissionTimer: Timer?
  private var permissionWatchers = 0
  private var accessibilityObserver: NSObjectProtocol?

  public init(environment: AppEnvironment) {
    self.environment = environment
    config = environment.configStore.load()
    refreshPermissions()
    launchAtLogin = environment.loginItem.isEnabled
    observeAccessibilityChanges()
  }

  public var hasRequiredPermissions: Bool {
    Permission.allCases.filter(\.isRequired).allSatisfy(grantedPermissions.contains)
  }

  public func refreshPermissions() {
    let granted = Set(Permission.allCases.filter(environment.permissions.isGranted))
    if granted != grantedPermissions { grantedPermissions = granted }
  }

  public func grant(_ permission: Permission) {
    environment.permissions.request(permission)
    environment.permissions.openSystemSettings(for: permission)
  }

  public func setLaunchAtLogin(_ enabled: Bool) {
    do {
      try environment.loginItem.setEnabled(enabled)
    } catch {
      lastError = "Could not change the login item: \(error.localizedDescription)"
    }
    launchAtLogin = environment.loginItem.isEnabled
  }

  /// Screen Recording has no change notification, so permission screens poll once a second,
  /// and only while one of them is on screen. Nothing polls while the app idles.
  public func beginWatchingPermissions() {
    permissionWatchers += 1
    refreshPermissions()
    guard permissionTimer == nil else { return }
    permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.refreshPermissions() }
    }
  }

  public func endWatchingPermissions() {
    permissionWatchers = max(0, permissionWatchers - 1)
    guard permissionWatchers == 0 else { return }
    permissionTimer?.invalidate()
    permissionTimer = nil
  }

  private func observeAccessibilityChanges() {
    // Undocumented but long-standing: posted whenever the Accessibility trust list changes.
    accessibilityObserver = DistributedNotificationCenter.default().addObserver(
      forName: Notification.Name("com.apple.accessibility.api"),
      object: nil,
      queue: .main
    ) { [weak self] _ in
      // The trust database settles a moment after the notification fires.
      Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(300))
        self?.refreshPermissions()
      }
    }
  }

  private func persist() {
    do {
      try environment.configStore.save(config)
    } catch {
      lastError = "Could not save settings: \(error.localizedDescription)"
      Log.app.error("Config save failed: \(String(describing: error))")
    }
  }
}
