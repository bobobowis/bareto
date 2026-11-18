import Foundation

public enum ActivationOutcome: Equatable, Sendable {
  case pressed
  case notFound
  /// The item would not take an accessibility press.
  case failed
}

/// Opens a menu bar item on the user's behalf: from the Command Bar, a per-item hotkey or a
/// command. It presses the item through accessibility and never touches the pointer.
@MainActor
public final class ItemActivator {
  private let store: MenuBarItemStore
  private let accessibility: any AccessibilityReading

  public init(store: MenuBarItemStore, accessibility: any AccessibilityReading) {
    self.store = store
    self.accessibility = accessibility
  }

  @discardableResult
  public func activate(_ id: MenuItemID) -> ActivationOutcome {
    if store.items.isEmpty { store.refresh() }
    guard let item = store.items.first(where: { $0.id == id }) else { return .notFound }
    let target = store.pressTarget(for: item)
    // On macOS 27 the slot holds the item's own button; pressing that reaches the owning app
    // directly. The slot itself is the fallback for slots that hold no button.
    let paths = store.source == .agent ? [target.path + [0], target.path] : [target.path]
    for path in paths where accessibility.perform("AXPress", pid: target.pid, root: target.root, path: path) {
      return .pressed
    }
    // An item macOS has dropped from a crowded bar can still be pressed in its own app.
    let own = store.menuTarget(for: item)
    return accessibility.perform("AXPress", pid: own.pid, root: own.root, path: own.path) ? .pressed : .failed
  }
}
