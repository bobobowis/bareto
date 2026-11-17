import CoreGraphics

/// Synthesized key presses. Posting them needs the Accessibility permission.
public enum KeyEvents {
  private static let vKey: CGKeyCode = 9

  /// Sends ⌘V to whichever app has keyboard focus. The Command Bar never activates Bareto,
  /// so that is still the app the user was typing in.
  public static func pasteIntoFrontmostApp() {
    let source = CGEventSource(stateID: .combinedSessionState)
    for keyDown in [true, false] {
      let event = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: keyDown)
      event?.flags = .maskCommand
      event?.post(tap: .cghidEventTap)
    }
  }
}
