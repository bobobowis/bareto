import CoreGraphics
import Foundation

public enum PointerInput: Equatable, Sendable {
  case moved(CGPoint)
  case scrolled(CGPoint, deltaY: CGFloat)
  case pressed(CGPoint)
  case hoverTimerFired
}

public enum PointerRevealAction: Equatable, Sendable {
  case reveal
  case interactionBegan
  case interactionEnded
  case startHoverTimer(TimeInterval)
  case cancelHoverTimer
}

/// Turns raw pointer events into reveal decisions: hover (after a pause, so a pointer merely
/// passing through the bar does nothing), scroll, and "the pointer is busy in the bar, do not
/// hide yet". Pure, so the rules can be tested without event monitors.
public struct PointerRevealTracker: Sendable {
  public var revealOnHover: Bool
  public var hoverDelay: TimeInterval
  public var revealOnScroll: Bool
  public private(set) var isInBar = false
  /// A click in the bar usually opens a menu; the reveal is held until the next click elsewhere.
  public private(set) var isHoldingForMenu = false
  private var hoverPending = false

  public init(revealOnHover: Bool = false, hoverDelay: TimeInterval = 0.25, revealOnScroll: Bool = false) {
    self.revealOnHover = revealOnHover
    self.hoverDelay = hoverDelay
    self.revealOnScroll = revealOnScroll
  }

  public mutating func handle(_ input: PointerInput, screens: [BarScreen]) -> [PointerRevealAction] {
    switch input {
    case .moved(let point):
      let inside = NotchGeometry.isInBar(point, screens: screens)
      guard inside != isInBar else { return [] }
      isInBar = inside
      var actions: [PointerRevealAction] = []
      if inside {
        actions.append(.interactionBegan)
        if revealOnHover {
          hoverPending = true
          actions.append(.startHoverTimer(hoverDelay))
        }
      } else {
        if hoverPending {
          hoverPending = false
          actions.append(.cancelHoverTimer)
        }
        if !isHoldingForMenu { actions.append(.interactionEnded) }
      }
      return actions
    case .hoverTimerFired:
      guard hoverPending else { return [] }
      hoverPending = false
      return isInBar && revealOnHover ? [.reveal] : []
    case .scrolled(let point, let deltaY):
      guard revealOnScroll, deltaY != 0, NotchGeometry.isInBar(point, screens: screens) else { return [] }
      return [.reveal]
    case .pressed(let point):
      if NotchGeometry.isInBar(point, screens: screens) {
        guard !isHoldingForMenu else { return [] }
        isHoldingForMenu = true
        return isInBar ? [] : [.interactionBegan]
      }
      guard isHoldingForMenu else { return [] }
      isHoldingForMenu = false
      return isInBar ? [] : [.interactionEnded]
    }
  }
}
