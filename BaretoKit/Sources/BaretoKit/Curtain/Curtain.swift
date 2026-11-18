import CoreGraphics
import Foundation

/// Hiding by covering. Bareto does not move items: the user drags the ones to hide to the left
/// of a marker, and a cover that looks like the empty bar is laid over them.
public struct CurtainSettings: Codable, Equatable, Sendable {
  public var enabled: Bool
  /// A second marker, further left. Items left of it stay covered when the rest are shown.
  public var alwaysHidden: Bool
  /// Resting the pointer on the cover shows the hidden items.
  public var revealOnHover: Bool
  /// Seconds after which shown items are covered again. Zero leaves them shown.
  public var rehideDelay: Double

  public init(enabled: Bool = false, alwaysHidden: Bool = false, revealOnHover: Bool = false, rehideDelay: Double = 10)
  {
    self.enabled = enabled
    self.alwaysHidden = alwaysHidden
    self.revealOnHover = revealOnHover
    self.rehideDelay = rehideDelay
  }
}

public enum CurtainState: String, Sendable {
  /// Everything left of the marker is covered.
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
  /// The stretch of one display's bar to cover, as a range of x positions, or nil when there is
  /// nothing to cover there. `items` are that display's items, leftmost first.
  ///
  /// The marker itself is never covered. Items macOS has overflowed out of the bar have no
  /// place in it and are left out.
  public static func cover(
    items: [MenuBarItem],
    state: CurtainState,
    alwaysHidden: Bool
  ) -> ClosedRange<CGFloat>? {
    let placed = items.filter { $0.isOnScreen && $0.frame.width > 0 }
    guard let marker = placed.first(where: { $0.id == BaretoItems.hiddenMarker }) else { return nil }
    let leftOfMarker = placed.filter { $0.frame.midX < marker.frame.minX }
    guard let start = leftOfMarker.map(\.frame.minX).min() else { return nil }

    switch state {
    case .allShown:
      return nil
    case .closed:
      return start...marker.frame.minX
    case .hiddenShown:
      // The always-hidden marker only counts while it stands left of the hidden marker.
      guard alwaysHidden,
        let inner = leftOfMarker.first(where: { $0.id == BaretoItems.alwaysHiddenMarker }),
        leftOfMarker.contains(where: { $0.frame.midX < inner.frame.minX })
      else { return nil }
      return start...inner.frame.maxX
    }
  }
}
