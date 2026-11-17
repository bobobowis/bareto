import Foundation
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
  static let toggleHidden = Self("toggleHidden")
  static let toggleAlwaysHidden = Self("toggleAlwaysHidden")
  static let toggleSecondaryBar = Self("toggleSecondaryBar")
  static let swapSections = Self("swapSections")
  static let toggleCommandBar = Self("toggleCommandBar")

  static let profilePrefix = "profile."

  /// The hotkey that switches to one profile.
  static func profile(_ id: UUID) -> Self { Self("\(profilePrefix)\(id.uuidString)") }

  static let itemPrefix = "item."

  /// The hotkey that shows and opens one menu bar item.
  static func item(_ id: MenuItemID) -> Self { Self("\(itemPrefix)\(id.bundleID)|\(id.key)") }

  var itemID: MenuItemID? {
    guard rawValue.hasPrefix(Self.itemPrefix) else { return nil }
    let parts = rawValue.dropFirst(Self.itemPrefix.count).split(separator: "|", maxSplits: 1)
    guard parts.count == 2 else { return nil }
    return MenuItemID(bundleID: String(parts[0]), key: String(parts[1]))
  }
}

/// Global hotkeys. KeyboardShortcuts registers them through Carbon hot keys, which need no
/// Input Monitoring permission and fire on the main thread.
@MainActor
final class HotkeyCenter: ObservableObject {
  private var registeredItems: Set<MenuItemID> = []
  var onItemHotkey: ((MenuItemID) -> Void)?

  func register(_ name: KeyboardShortcuts.Name, action: @escaping @MainActor () -> Void) {
    KeyboardShortcuts.onKeyUp(for: name) {
      MainActor.assumeIsolated { action() }
    }
  }

  private var registeredProfiles: Set<UUID> = []
  var onProfileHotkey: ((UUID) -> Void)?

  func registerProfile(_ id: UUID) {
    guard registeredProfiles.insert(id).inserted else { return }
    register(.profile(id)) { [weak self] in self?.onProfileHotkey?(id) }
  }

  /// Makes the hotkey recorded for `id` (now or later) open that item.
  func registerItem(_ id: MenuItemID) {
    guard registeredItems.insert(id).inserted else { return }
    register(.item(id)) { [weak self] in self?.onItemHotkey?(id) }
  }

  /// KeyboardShortcuts keeps recorded shortcuts in UserDefaults under "KeyboardShortcuts_<name>".
  /// Item hotkeys recorded in earlier sessions are found there and hooked up again.
  func registerSavedItemHotkeys(defaults: UserDefaults = .standard) {
    let prefix = "KeyboardShortcuts_"
    for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix + KeyboardShortcuts.Name.itemPrefix)
    {
      if let id = KeyboardShortcuts.Name(String(key.dropFirst(prefix.count))).itemID { registerItem(id) }
    }
  }
}
