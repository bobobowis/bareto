import Foundation

public struct LayoutApplyResult: Equatable, Sendable {
  public var planned: Int
  public var moved: Int
  public var failed: [MenuItemID]
  /// The failed items that were out of reach: with every section revealed they still did not fit
  /// on the display, so the system kept them in its own overflow, where nothing can be dragged.
  public var outOfReach: [MenuItemID] = []

  public var succeeded: Bool { failed.isEmpty }
}

/// Makes the real menu bar match a wanted layout: plans the moves, drags each item, checks the
/// result after every drag and retries the ones that did not land.
@MainActor
public final class LayoutCoordinator {
  private let store: MenuBarItemStore
  private let mover: any ItemMoving
  private let reveal: RevealController
  private let settle: Duration
  private let maxAttempts: Int
  public private(set) var isApplying = false

  public init(
    store: MenuBarItemStore,
    mover: any ItemMoving,
    reveal: RevealController,
    settle: Duration = .milliseconds(350),
    maxAttempts: Int = 3
  ) {
    self.store = store
    self.mover = mover
    self.reveal = reveal
    self.settle = settle
    self.maxAttempts = maxAttempts
  }

  /// The current bar as a layout. Everything is revealed first: hidden items report no usable
  /// position while they are out of the bar.
  public func captureCurrentLayout() async -> BarLayout? {
    await withEverythingRevealed {
      guard self.store.items.contains(where: { $0.baretoKind == .hiddenDivider }) else { return nil }
      return BarLayout(self.store.sections)
    }
  }

  public func apply(_ layout: BarLayout, newItemPlacement: MenuBarSection = .shown) async -> LayoutApplyResult {
    guard !isApplying else {
      Log.menuBar.error("Move: dropped, another arrangement is still running")
      return LayoutApplyResult(planned: 0, moved: 0, failed: [])
    }
    isApplying = true
    defer { isApplying = false }
    return await withEverythingRevealed {
      let current = self.store.items.map(\.id)
      let target = LayoutPlanner.targetOrder(current: current, layout: layout, newItemPlacement: newItemPlacement)
      let moves = LayoutPlanner.moves(from: current, to: target)
      let onScreen = self.store.items.filter(\.isOnScreen).count
      Log.menuBar.notice(
        "Move: \(moves.count) planned, \(onScreen) of \(self.store.items.count) items on screen")
      var result = LayoutApplyResult(planned: moves.count, moved: 0, failed: [])
      for move in moves {
        if await self.performVerified(move) {
          result.moved += 1
        } else {
          result.failed.append(move.item)
          if self.store.items.first(where: { $0.id == move.item })?.isOnScreen == false {
            result.outOfReach.append(move.item)
          }
        }
      }
      return result
    }
  }

  /// Puts the current arrangement back in canonical form: every section's items left of that
  /// section's fillers and divider. Needed after the user rearranges by hand, because an item
  /// dropped beside a divider lands between the divider and its (then absent) fillers.
  @discardableResult
  public func normalize() async -> LayoutApplyResult {
    guard !isApplying else { return LayoutApplyResult(planned: 0, moved: 0, failed: []) }
    isApplying = true
    defer { isApplying = false }
    return await withEverythingRevealed {
      let current = self.store.items.map(\.id)
      let target = LayoutPlanner.targetOrder(current: current, layout: BarLayout(self.store.sections))
      let moves = LayoutPlanner.moves(from: current, to: target)
      var result = LayoutApplyResult(planned: moves.count, moved: 0, failed: [])
      for move in moves {
        if await self.performVerified(move) {
          result.moved += 1
        } else {
          result.failed.append(move.item)
        }
      }
      return result
    }
  }

  /// Puts the named items back into the hidden sections and everything else into the shown one,
  /// whatever the bar looks like now. Used at launch with the sections saved by the last run.
  @discardableResult
  public func restore(hidden: [MenuItemID], alwaysHidden: [MenuItemID]) async -> LayoutApplyResult {
    guard !isApplying else { return LayoutApplyResult(planned: 0, moved: 0, failed: []) }
    isApplying = true
    defer { isApplying = false }
    return await withEverythingRevealed {
      let current = self.store.items.map(\.id)
      let tucked = Set(hidden + alwaysHidden)
      let layout = BarLayout(
        shown: self.store.items.filter { !tucked.contains($0.id) && $0.baretoKind != .filler && !$0.isDivider }
          .map(\.id),
        hidden: hidden,
        alwaysHidden: alwaysHidden
      )
      let target = LayoutPlanner.targetOrder(current: current, layout: layout)
      let moves = LayoutPlanner.moves(from: current, to: target)
      var result = LayoutApplyResult(planned: moves.count, moved: 0, failed: [])
      for move in moves {
        if await self.performVerified(move) {
          result.moved += 1
        } else {
          result.failed.append(move.item)
        }
      }
      return result
    }
  }

  private func performVerified(_ move: ItemMove) async -> Bool {
    for attempt in 0..<maxAttempts {
      if isSatisfied(move) { return true }
      guard await mover.perform(move, items: store.items) else { return false }
      // Back off a little more on each retry; the bar animates items into place.
      try? await Task.sleep(for: settle * (attempt + 1))
      store.refresh()
      if !isSatisfied(move) {
        Log.menuBar.error("Move: \(move.item.key, privacy: .public) did not land, attempt \(attempt + 1)")
      }
    }
    return isSatisfied(move)
  }

  private func isSatisfied(_ move: ItemMove) -> Bool {
    let order = store.items.map(\.id)
    guard let itemIndex = order.firstIndex(of: move.item) else { return false }
    switch move.destination {
    case .leftOf(let anchor):
      return order.firstIndex(of: anchor) == itemIndex + 1
    case .rightOf(let anchor):
      return order.firstIndex(of: anchor) == itemIndex - 1
    }
  }

  private func withEverythingRevealed<T>(_ body: () async -> T) async -> T {
    let before = reveal.state
    let fullyRevealed = RevealState(hiddenShown: true, alwaysHiddenShown: true)
    if before != fullyRevealed {
      if !before.hiddenShown { reveal.send(.showHidden) }
      if !reveal.state.alwaysHiddenShown { reveal.send(.toggleAlwaysHidden) }
    }
    reveal.send(.interactionBegan)
    reveal.setArranging(true)
    try? await Task.sleep(for: settle * 2)
    store.refresh()
    let value = await body()
    reveal.setArranging(false)
    reveal.send(.interactionEnded)
    if !before.isAnythingShown {
      reveal.send(.hideAll)
    } else if !before.alwaysHiddenShown, reveal.state.alwaysHiddenShown {
      reveal.send(.toggleAlwaysHidden)
    }
    store.scheduleRefresh()
    return value
  }
}
