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
/// over the ones picked in Settings, wherever they sit, and over everything left of a marker.
public struct CurtainSettings: Codable, Equatable, Sendable {
  public var enabled: Bool
  /// Items picked as hidden, in no particular order.
  public var hidden: [MenuItemID]
  /// Items picked as always hidden.
  public var alwaysHiddenItems: [MenuItemID]
  /// A second marker, further left. Items left of it stay covered when the rest are shown.
  public var alwaysHidden: Bool
  /// Resting the pointer on a cover shows the hidden items.
  public var revealOnHover: Bool
  /// Seconds after which shown items are covered again. Zero leaves them shown.
  public var rehideDelay: Double

  public init(
    enabled: Bool = false,
    hidden: [MenuItemID] = [],
    alwaysHiddenItems: [MenuItemID] = [],
    alwaysHidden: Bool = false,
    revealOnHover: Bool = false,
    rehideDelay: Double = 10
  ) {
    self.enabled = enabled
    self.hidden = hidden
    self.alwaysHiddenItems = alwaysHiddenItems
    self.alwaysHidden = alwaysHidden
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
  /// An item is covered when it was picked in Settings or stands left of the marker. Neighbours
  /// that are both covered share one stretch. Bareto's icon and the marker are never covered,
  /// and items macOS has overflowed out of the bar have no place in it and are left out.
  public static func covers(
    items: [MenuBarItem],
    state: CurtainState,
    settings: CurtainSettings
  ) -> [ClosedRange<CGFloat>] {
    guard state != .allShown else { return [] }
    let placed = items.filter { $0.isOnScreen && $0.frame.width > 0 }.sorted { $0.frame.minX < $1.frame.minX }
    let marker = placed.first { $0.id == BaretoItems.hiddenMarker }
    // The always-hidden marker only counts while it stands left of the hidden marker.
    let inner = placed.first { item in
      guard settings.alwaysHidden, item.id == BaretoItems.alwaysHiddenMarker, let marker else { return false }
      return item.frame.midX < marker.frame.minX
    }

    func isCovered(_ item: MenuBarItem) -> Bool {
      if item.id == BaretoItems.hiddenMarker || item.id == BaretoItems.appIcon { return false }
      let picked = settings.placement(of: item.id)
      if picked == .alwaysHidden { return true }
      if let inner, item.frame.midX < inner.frame.minX { return true }
      guard state == .closed else { return false }
      if picked == .hidden { return true }
      if let marker, item.frame.midX < marker.frame.minX { return true }
      return false
    }

    var ranges: [ClosedRange<CGFloat>] = []
    var covered = placed.map(isCovered)
    // The always-hidden marker is covered along with what it guards, and only then.
    if let inner, let index = placed.firstIndex(where: { $0.id == inner.id }) {
      covered[index] = index > 0 && covered[index - 1]
    }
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
