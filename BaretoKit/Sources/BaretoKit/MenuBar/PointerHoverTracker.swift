import CoreGraphics
import Foundation

public enum PointerInput: Equatable, Sendable {
  case moved(CGPoint)
  case hoverTimerFired
}

public enum PointerHoverAction: Equatable, Sendable {
  case open
  case startHoverTimer(TimeInterval)
  case cancelHoverTimer
}

/// Decides when the pointer has rested in the menu bar long enough to open the Secondary Bar:
/// after a pause, so a pointer merely passing through the bar does nothing. Pure, so the rule
/// can be tested without event monitors.
public struct PointerHoverTracker: Sendable {
  public var hoverDelay: TimeInterval
  public private(set) var isInBar = false
  private var hoverPending = false

  public init(hoverDelay: TimeInterval = 0.25) {
    self.hoverDelay = hoverDelay
  }

  public mutating func handle(_ input: PointerInput, screens: [BarScreen]) -> [PointerHoverAction] {
    switch input {
    case .moved(let point):
      let inside = NotchGeometry.isInBar(point, screens: screens)
      guard inside != isInBar else { return [] }
      isInBar = inside
      if inside {
        hoverPending = true
        return [.startHoverTimer(hoverDelay)]
      }
      guard hoverPending else { return [] }
      hoverPending = false
      return [.cancelHoverTimer]
    case .hoverTimerFired:
      guard hoverPending else { return [] }
      hoverPending = false
      return isInBar ? [.open] : []
    }
  }
}
