import AppKit
import ApplicationServices

public enum Permission: String, CaseIterable, Codable, Sendable, Identifiable {
  case accessibility
  case screenRecording

  public var id: String { rawValue }

  public var title: String {
    switch self {
    case .accessibility: "Accessibility"
    case .screenRecording: "Screen Recording"
    }
  }

  public var rationale: String {
    switch self {
    case .accessibility:
      "Needed to find, move and click menu bar items. Bareto cannot manage the menu bar without it."
    case .screenRecording:
      "Optional. Shows live images of menu bar items. Without it, Bareto shows each app's icon instead."
    }
  }

  public var isRequired: Bool { self == .accessibility }

  public var symbolName: String {
    switch self {
    case .accessibility: "figure.arms.open"
    case .screenRecording: "rectangle.dashed.badge.record"
    }
  }

  var settingsURL: URL? {
    let anchor =
      switch self {
      case .accessibility: "Privacy_Accessibility"
      case .screenRecording: "Privacy_ScreenCapture"
      }
    return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")
  }
}

@MainActor
public protocol PermissionsProviding: AnyObject {
  func isGranted(_ permission: Permission) -> Bool
  /// Shows the system prompt where one exists. The grant itself always happens in System Settings.
  func request(_ permission: Permission)
  func openSystemSettings(for permission: Permission)
}

public final class SystemPermissions: PermissionsProviding {
  public init() {}

  public func isGranted(_ permission: Permission) -> Bool {
    switch permission {
    case .accessibility: AXIsProcessTrusted()
    case .screenRecording: CGPreflightScreenCaptureAccess()
    }
  }

  public func request(_ permission: Permission) {
    switch permission {
    case .accessibility:
      // The literal is kAXTrustedCheckOptionPrompt; the imported global is not concurrency-safe.
      let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
      _ = AXIsProcessTrustedWithOptions(options)
    case .screenRecording:
      _ = CGRequestScreenCaptureAccess()
    }
  }

  public func openSystemSettings(for permission: Permission) {
    guard let url = permission.settingsURL else { return }
    NSWorkspace.shared.open(url)
  }
}

public final class FakePermissions: PermissionsProviding {
  public var granted: Set<Permission>
  public private(set) var requested: [Permission] = []
  public private(set) var openedSettings: [Permission] = []

  public init(granted: Set<Permission> = []) { self.granted = granted }

  public func isGranted(_ permission: Permission) -> Bool { granted.contains(permission) }

  public func request(_ permission: Permission) { requested.append(permission) }

  public func openSystemSettings(for permission: Permission) { openedSettings.append(permission) }
}
