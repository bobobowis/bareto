import KeyboardShortcuts

extension KeyboardShortcuts.Name {
  static let toggleHidden = Self("toggleHidden")
  static let toggleAlwaysHidden = Self("toggleAlwaysHidden")
  static let toggleSecondaryBar = Self("toggleSecondaryBar")
  static let swapSections = Self("swapSections")
}

/// Global hotkeys. KeyboardShortcuts registers them through Carbon hot keys, which need no
/// Input Monitoring permission and fire on the main thread.
@MainActor
final class HotkeyCenter {
  func register(_ name: KeyboardShortcuts.Name, action: @escaping @MainActor () -> Void) {
    KeyboardShortcuts.onKeyUp(for: name) {
      MainActor.assumeIsolated { action() }
    }
  }
}
