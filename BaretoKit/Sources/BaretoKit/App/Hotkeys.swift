import KeyboardShortcuts

extension KeyboardShortcuts.Name {
  static let toggleHidden = Self("toggleHidden")
  static let toggleAlwaysHidden = Self("toggleAlwaysHidden")
}

/// Global hotkeys. KeyboardShortcuts registers them through Carbon hot keys, which need no
/// Input Monitoring permission and fire on the main thread.
@MainActor
final class HotkeyCenter {
  init(reveal: RevealController) {
    KeyboardShortcuts.onKeyUp(for: .toggleHidden) { [weak reveal] in
      MainActor.assumeIsolated { reveal?.send(.toggleHidden) }
    }
    KeyboardShortcuts.onKeyUp(for: .toggleAlwaysHidden) { [weak reveal] in
      MainActor.assumeIsolated { reveal?.send(.toggleAlwaysHidden) }
    }
  }
}
