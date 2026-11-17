import Foundation

/// The per-host global defaults domain, where macOS keeps the status item spacing overrides.
public protocol HostDefaultsStoring: AnyObject {
  func integer(forKey key: String) -> Int?
  func set(_ value: Int?, forKey key: String)
}

public final class SystemHostDefaults: HostDefaultsStoring {
  public init() {}

  public func integer(forKey key: String) -> Int? {
    CFPreferencesCopyValue(
      key as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost
    ) as? Int
  }

  public func set(_ value: Int?, forKey key: String) {
    CFPreferencesSetValue(
      key as CFString, value as CFNumber?, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser,
      kCFPreferencesCurrentHost)
    CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
  }
}

public final class FakeHostDefaults: HostDefaultsStoring {
  public var values: [String: Int] = [:]

  public init() {}

  public func integer(forKey key: String) -> Int? { values[key] }

  public func set(_ value: Int?, forKey key: String) { values[key] = value }
}

/// Tightens the gaps between status items through two undocumented but long-standing system
/// defaults. Apps read them at launch, so a change shows only in apps started afterwards.
public struct SpacingController {
  public static let spacingKey = "NSStatusItemSpacing"
  public static let paddingKey = "NSStatusItemSelectionPadding"

  private let defaults: any HostDefaultsStoring

  public init(defaults: any HostDefaultsStoring) { self.defaults = defaults }

  /// The preset the system is set to now; `nil` when the values match none (set by another tool).
  public var current: SpacingPreset? {
    let spacing = defaults.integer(forKey: Self.spacingKey)
    let padding = defaults.integer(forKey: Self.paddingKey)
    return SpacingPreset.allCases.first { preset in
      preset.values?.spacing == spacing && preset.values?.padding == padding
    }
  }

  /// Returns true when something was written.
  @discardableResult
  public func apply(_ preset: SpacingPreset) -> Bool {
    guard current != preset else { return false }
    defaults.set(preset.values?.spacing, forKey: Self.spacingKey)
    defaults.set(preset.values?.padding, forKey: Self.paddingKey)
    return true
  }

  /// Puts the system back to its own spacing. Used when Bareto is being removed.
  public func restoreSystemDefault() { apply(.standard) }
}
