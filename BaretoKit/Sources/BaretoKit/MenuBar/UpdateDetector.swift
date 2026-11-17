import CoreGraphics
import Foundation

/// Spots hidden items whose appearance changed, for "show briefly when this item changes".
///
/// An item counts as changed when its title or its width differs from the last reading: a sync
/// icon gaining a badge, a counter ticking up. Detection happens when the item list is read
/// again, so a change is noticed at the next refresh rather than the instant it happens.
public struct UpdateDetector: Sendable {
  private struct Signature: Equatable, Sendable {
    var title: String
    var width: CGFloat
  }

  private var known: [MenuItemID: Signature] = [:]

  public init() {}

  /// Returns the watched items that changed since the previous call. The first sighting of an
  /// item never counts: there is nothing to compare it with.
  public mutating func changedItems(in items: [MenuBarItem], watching watched: Set<MenuItemID>) -> [MenuBarItem] {
    var changed: [MenuBarItem] = []
    var current: [MenuItemID: Signature] = [:]
    for item in items {
      // An item that is out of the bar reports no reliable width, so only its title is compared.
      let previous = known[item.id]
      let width = item.isOnScreen ? item.frame.width : previous?.width ?? 0
      let signature = Signature(title: item.title, width: width)
      current[item.id] = signature
      if watched.contains(item.id), let previous, previous != signature { changed.append(item) }
    }
    known = current
    return changed
  }
}
