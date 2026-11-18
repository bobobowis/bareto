import Foundation

/// Where a moved item should land.
public enum MoveDestination: Equatable, Sendable {
  case leftOf(MenuItemID)
  case rightOf(MenuItemID)
}

public struct ItemMove: Equatable, Sendable {
  public var item: MenuItemID
  public var destination: MoveDestination

  public init(item: MenuItemID, destination: MoveDestination) {
    self.item = item
    self.destination = destination
  }
}

/// Works out the fewest single-item moves that turn the current bar order into a wanted layout.
/// Every move is a synthesized drag, which is slow and visible, so fewer is better.
public enum LayoutPlanner {
  /// The full bar order a layout asks for. Items the layout does not mention keep their current
  /// section and stay next to their current left neighbour.
  public static func targetOrder(
    current: [MenuItemID],
    layout: BarLayout,
    newItemPlacement: MenuBarSection = .shown
  ) -> [MenuItemID] {
    let present = Set(current)
    // Fillers travel with their divider: they sit directly left of it, right of the section's items.
    let hiddenFillers = current.filter { BaretoItems.isFiller($0, group: "hidden") }
    let alwaysHiddenFillers = current.filter { BaretoItems.isFiller($0, group: "alwaysHidden") }
    let dividers = [BaretoItems.alwaysHiddenDivider, BaretoItems.hiddenDivider] + hiddenFillers + alwaysHiddenFillers
    func wanted(_ ids: [MenuItemID]) -> [MenuItemID] {
      var seen = Set<MenuItemID>()
      return ids.filter { present.contains($0) && !dividers.contains($0) && seen.insert($0).inserted }
    }
    // Bareto's own icon is the way back to everything else, so no layout may hide it.
    let icon = BaretoItems.appIcon
    var alwaysHidden = wanted(layout.alwaysHidden).filter { $0 != icon }
    var hidden = wanted(layout.hidden).filter { !alwaysHidden.contains($0) && $0 != icon }
    var shown = wanted(layout.shown).filter { !alwaysHidden.contains($0) && !hidden.contains($0) }
    if present.contains(icon), !shown.contains(icon) { shown.insert(icon, at: 0) }

    let mentioned = Set(alwaysHidden + hidden + shown)
    let currentSections = sections(of: current)
    for (index, id) in current.enumerated() where !mentioned.contains(id) && !dividers.contains(id) {
      let section = currentSections[id] ?? newItemPlacement
      let leftNeighbour = current[..<index].last { !dividers.contains($0) }
      func insert(into list: inout [MenuItemID]) {
        if let leftNeighbour, let position = list.firstIndex(of: leftNeighbour) {
          list.insert(id, at: position + 1)
        } else {
          list.insert(id, at: 0)
        }
      }
      switch section {
      case .alwaysHidden: insert(into: &alwaysHidden)
      case .hidden: insert(into: &hidden)
      case .shown: insert(into: &shown)
      }
    }

    var order = alwaysHidden + alwaysHiddenFillers
    if present.contains(BaretoItems.alwaysHiddenDivider) { order.append(BaretoItems.alwaysHiddenDivider) }
    order += hidden + hiddenFillers
    if present.contains(BaretoItems.hiddenDivider) { order.append(BaretoItems.hiddenDivider) }
    order += shown
    return order
  }

  private static func sections(of order: [MenuItemID]) -> [MenuItemID: MenuBarSection] {
    let hiddenIndex = order.firstIndex(of: BaretoItems.hiddenDivider)
    let alwaysHiddenIndex = order.firstIndex(of: BaretoItems.alwaysHiddenDivider)
    var result: [MenuItemID: MenuBarSection] = [:]
    for (index, id) in order.enumerated() {
      guard let hiddenIndex else {
        result[id] = .shown
        continue
      }
      if index > hiddenIndex {
        result[id] = .shown
      } else if let alwaysHiddenIndex, alwaysHiddenIndex < hiddenIndex, index < alwaysHiddenIndex {
        result[id] = .alwaysHidden
      } else {
        result[id] = .hidden
      }
    }
    return result
  }

  /// Moves that reorder `current` into `target`. Both must hold the same items. Items on a
  /// longest already-ordered run stay put; every other item moves once, next to an item that is
  /// already in its final place. `pinned` items are never moved (the system refuses to move some).
  public static func moves(
    from current: [MenuItemID],
    to target: [MenuItemID],
    pinned: Set<MenuItemID> = []
  ) -> [ItemMove] {
    let targetIndex = Dictionary(uniqueKeysWithValues: target.enumerated().map { ($1, $0) })
    let sequence = current.compactMap { targetIndex[$0] }
    var settled = Set(longestIncreasingRun(sequence).map { target[$0] })
    settled.formUnion(pinned)

    var moves: [ItemMove] = []
    for (index, id) in target.enumerated() where !settled.contains(id) {
      if index > 0 {
        // Everything left of this position has been settled by now.
        moves.append(ItemMove(item: id, destination: .rightOf(target[index - 1])))
      } else if let anchor = target.dropFirst().first(where: settled.contains) {
        moves.append(ItemMove(item: id, destination: .leftOf(anchor)))
      } else if target.count > 1 {
        moves.append(ItemMove(item: id, destination: .leftOf(target[1])))
      }
      settled.insert(id)
    }
    return moves
  }

  /// Applies moves to an order, the way the bar would. Used to check plans.
  public static func apply(_ moves: [ItemMove], to order: [MenuItemID]) -> [MenuItemID] {
    var order = order
    for move in moves {
      guard let from = order.firstIndex(of: move.item) else { continue }
      order.remove(at: from)
      switch move.destination {
      case .leftOf(let anchor):
        order.insert(move.item, at: order.firstIndex(of: anchor) ?? 0)
      case .rightOf(let anchor):
        order.insert(move.item, at: order.firstIndex(of: anchor).map { $0 + 1 } ?? order.count)
      }
    }
    return order
  }

  /// Values of a longest strictly increasing subsequence, by patience sorting.
  static func longestIncreasingRun(_ values: [Int]) -> [Int] {
    var tails: [Int] = []
    var tailPositions: [Int] = []
    var previous = [Int](repeating: -1, count: values.count)
    for (position, value) in values.enumerated() {
      var low = 0
      var high = tails.count
      while low < high {
        let middle = (low + high) / 2
        if tails[middle] < value { low = middle + 1 } else { high = middle }
      }
      if low == tails.count {
        tails.append(value)
        tailPositions.append(position)
      } else {
        tails[low] = value
        tailPositions[low] = position
      }
      previous[position] = low > 0 ? tailPositions[low - 1] : -1
    }
    var run: [Int] = []
    var position = tailPositions.last ?? -1
    while position >= 0 {
      run.append(values[position])
      position = previous[position]
    }
    return run.reversed()
  }
}
