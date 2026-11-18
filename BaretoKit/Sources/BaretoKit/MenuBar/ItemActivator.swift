import CoreGraphics
import Foundation

public enum ActivationOutcome: Equatable, Sendable {
  case pressed
  /// The accessibility press was refused, so a click was synthesized on the item instead.
  case clicked
  case notFound
  case failed
}

/// Opens a menu bar item on the user's behalf: from the Secondary Bar, the Command Bar or a
/// per-item hotkey. A hidden item is revealed first and stays revealed while its menu is open.
@MainActor
public final class ItemActivator {
  private let store: MenuBarItemStore
  private let accessibility: any AccessibilityReading
  private let pointer: any PointerEventPosting
  private let reveal: RevealController
  private let settle: Duration
  /// How long the reveal is held after a press when nothing else reports the menu closing.
  private let menuHold: Duration
  private var holdTask: Task<Void, Never>?

  public init(
    store: MenuBarItemStore,
    accessibility: any AccessibilityReading,
    pointer: any PointerEventPosting,
    reveal: RevealController,
    settle: Duration = .milliseconds(350),
    menuHold: Duration = .seconds(20)
  ) {
    self.store = store
    self.accessibility = accessibility
    self.pointer = pointer
    self.reveal = reveal
    self.settle = settle
    self.menuHold = menuHold
  }

  @discardableResult
  public func activate(_ id: MenuItemID) async -> ActivationOutcome {
    if store.items.isEmpty { store.refresh() }
    guard let section = store.sections.section(of: id) else { return .notFound }
    await revealIfNeeded(section)
    guard let item = store.items.first(where: { $0.id == id }) else { return .notFound }

    reveal.send(.interactionBegan)
    let outcome = press(item)
    holdTask?.cancel()
    holdTask = Task { [weak self, menuHold] in
      try? await Task.sleep(for: menuHold)
      guard !Task.isCancelled else { return }
      self?.reveal.send(.interactionEnded)
    }
    if outcome == .failed { endHold() }
    return outcome
  }

  /// Called when the pointer tracker sees the menu being dismissed.
  public func endHold() {
    holdTask?.cancel()
    holdTask = nil
    reveal.send(.interactionEnded)
  }

  private func revealIfNeeded(_ section: MenuBarSection) async {
    let needsReveal: Bool =
      switch section {
      case .shown: false
      case .hidden: !reveal.state.hiddenShown
      case .alwaysHidden: !reveal.state.alwaysHiddenShown
      }
    guard needsReveal else { return }
    if section == .alwaysHidden {
      reveal.send(.toggleAlwaysHidden)
    } else {
      reveal.send(.showHidden)
    }
    // The bar needs a moment to lay the items back out before they have frames to press.
    try? await Task.sleep(for: settle)
    store.refresh()
  }

  private func press(_ item: MenuBarItem) -> ActivationOutcome {
    let target = store.pressTarget(for: item)
    // On macOS 27 the slot holds the item's own button; pressing that reaches the owning app
    // directly. The slot itself is the fallback for slots that hold no button.
    let paths = store.strategy == .overflow ? [target.path + [0], target.path] : [target.path]
    for path in paths where accessibility.perform("AXPress", pid: target.pid, root: target.root, path: path) {
      return .pressed
    }
    guard item.isOnScreen, item.frame.width > 0 else { return .failed }
    let center = CGPoint(x: item.frame.midX, y: item.frame.midY)
    let restore = pointer.pointerLocation
    pointer.post(PointerEvent(.down, at: center, command: false))
    pointer.post(PointerEvent(.up, at: center, command: false))
    pointer.warp(to: restore)
    return .clicked
  }
}
