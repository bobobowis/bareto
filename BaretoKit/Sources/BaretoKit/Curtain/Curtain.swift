import CoreGraphics
import Foundation

/// How one item is treated by the cover.
public enum CurtainPlacement: String, Codable, CaseIterable, Sendable {
  case shown
  /// Covered until the hidden items are asked for.
  case hidden
  /// Covered even while the hidden items show.
  case alwaysHidden

  public var title: String {
    switch self {
    case .shown: "Shown"
    case .hidden: "Hidden"
    case .alwaysHidden: "Always hidden"
    }
  }
}

/// Hiding by covering. Bareto does not move items: a cover that looks like the empty bar is laid
/// over the ones picked in Settings, wherever they sit. Where an item sits never hides it.
public struct CurtainSettings: Codable, Equatable, Sendable {
  public var enabled: Bool
  /// Items picked as hidden, in no particular order.
  public var hidden: [MenuItemID]
  /// Items picked as always hidden.
  public var alwaysHiddenItems: [MenuItemID]
  /// Resting the pointer on a cover shows the hidden items.
  public var revealOnHover: Bool
  /// Seconds after which shown items are covered again. Zero leaves them shown.
  public var rehideDelay: Double

  public init(
    enabled: Bool = false,
    hidden: [MenuItemID] = [],
    alwaysHiddenItems: [MenuItemID] = [],
    revealOnHover: Bool = false,
    rehideDelay: Double = 10
  ) {
    self.enabled = enabled
    self.hidden = hidden
    self.alwaysHiddenItems = alwaysHiddenItems
    self.revealOnHover = revealOnHover
    self.rehideDelay = rehideDelay
  }

  public func placement(of id: MenuItemID) -> CurtainPlacement {
    if alwaysHiddenItems.contains(id) { return .alwaysHidden }
    return hidden.contains(id) ? .hidden : .shown
  }

  public mutating func place(_ id: MenuItemID, at placement: CurtainPlacement) {
    hidden.removeAll { $0 == id }
    alwaysHiddenItems.removeAll { $0 == id }
    switch placement {
    case .shown: break
    case .hidden: hidden.append(id)
    case .alwaysHidden: alwaysHiddenItems.append(id)
    }
  }
}

public enum CurtainState: String, Sendable {
  /// Every hidden item is covered.
  case closed
  /// The hidden items show; the always-hidden ones stay covered.
  case hiddenShown
  /// Nothing is covered.
  case allShown

  /// A plain click on the marker.
  public var toggled: CurtainState { self == .closed ? .hiddenShown : .closed }

  /// An Option-click on the marker.
  public var toggledAll: CurtainState { self == .allShown ? .closed : .allShown }
}

public enum CurtainLayout {
  /// The stretches of one display's bar to cover, as ranges of x positions, leftmost first.
  /// `items` are that display's items, leftmost first.
  ///
  /// An item is covered when it was picked in Settings. Neighbours that are both covered share one
  /// stretch. Bareto's icon and the marker are never covered, and items macOS has overflowed out of
  /// the bar have no place in it and are left out.
  public static func covers(
    items: [MenuBarItem],
    state: CurtainState,
    settings: CurtainSettings
  ) -> [ClosedRange<CGFloat>] {
    guard state != .allShown else { return [] }
    let placed = items.filter { $0.isOnScreen && $0.frame.width > 0 }.sorted { $0.frame.minX < $1.frame.minX }

    func isCovered(_ item: MenuBarItem) -> Bool {
      if item.baretoKind == .marker || item.id == BaretoItems.appIcon { return false }
      switch settings.placement(of: item.id) {
      case .alwaysHidden: return true
      case .hidden: return state == .closed
      case .shown: return false
      }
    }

    var ranges: [ClosedRange<CGFloat>] = []
    let covered = placed.map(isCovered)
    var run: ClosedRange<CGFloat>?
    for (item, isCovered) in zip(placed, covered) {
      if isCovered {
        let start = run?.lowerBound ?? item.frame.minX
        run = start...max(item.frame.maxX, start)
      } else if let finished = run {
        ranges.append(finished)
        run = nil
      }
    }
    if let run { ranges.append(run) }
    return ranges
  }
}
