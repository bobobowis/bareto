import CoreGraphics
import Foundation

public struct PointerEvent: Equatable, Sendable {
  public enum Kind: String, Sendable {
    case move
    case down
    case drag
    case up
  }

  public var kind: Kind
  public var location: CGPoint
  public var command: Bool

  public init(_ kind: Kind, at location: CGPoint, command: Bool) {
    self.kind = kind
    self.location = location
    self.command = command
  }
}

/// The pointer events of a ⌘-drag: the one gesture macOS accepts for rearranging status items.
public enum DragGesture {
  public static func events(from start: CGPoint, to end: CGPoint, steps: Int = 12) -> [PointerEvent] {
    let steps = max(steps, 2)
    var events = [PointerEvent(.move, at: start, command: false), PointerEvent(.down, at: start, command: true)]
    for step in 1...steps {
      let progress = CGFloat(step) / CGFloat(steps)
      let point = CGPoint(x: start.x + (end.x - start.x) * progress, y: start.y + (end.y - start.y) * progress)
      events.append(PointerEvent(.drag, at: point, command: true))
    }
    // A last drag event on the spot lets the bar settle on the drop position before the release.
    events.append(PointerEvent(.drag, at: end, command: true))
    events.append(PointerEvent(.up, at: end, command: true))
    return events
  }

  /// Where to drop an item so it lands on the wanted side of `anchor`.
  public static func dropPoint(for destination: MoveDestination, in items: [MenuBarItem]) -> CGPoint? {
    switch destination {
    case .leftOf(let id):
      guard let anchor = items.first(where: { $0.id == id }) else { return nil }
      return CGPoint(x: anchor.frame.minX, y: anchor.frame.midY)
    case .rightOf(let id):
      guard let anchor = items.first(where: { $0.id == id }) else { return nil }
      return CGPoint(x: anchor.frame.maxX, y: anchor.frame.midY)
    }
  }
}

@MainActor
public protocol PointerEventPosting: AnyObject {
  var pointerLocation: CGPoint { get }
  func post(_ event: PointerEvent)
  func warp(to location: CGPoint)
}

public final class SystemPointerEvents: PointerEventPosting {
  public init() {}

  public var pointerLocation: CGPoint { CGEvent(source: nil)?.location ?? .zero }

  public func post(_ event: PointerEvent) {
    let type: CGEventType =
      switch event.kind {
      case .move: .mouseMoved
      case .down: .leftMouseDown
      case .drag: .leftMouseDragged
      case .up: .leftMouseUp
      }
    guard
      let cgEvent = CGEvent(
        mouseEventSource: CGEventSource(stateID: .hidSystemState),
        mouseType: type,
        mouseCursorPosition: event.location,
        mouseButton: .left
      )
    else { return }
    cgEvent.flags = event.command ? .maskCommand : []
    cgEvent.post(tap: .cghidEventTap)
  }

  public func warp(to location: CGPoint) { CGWarpMouseCursorPosition(location) }
}

public final class FakePointerEvents: PointerEventPosting {
  public var pointerLocation = CGPoint(x: 500, y: 500)
  public private(set) var posted: [PointerEvent] = []
  public private(set) var warps: [CGPoint] = []
  public var onGestureEnd: ((_ start: CGPoint, _ end: CGPoint) -> Void)?
  private var gestureStart: CGPoint?

  public init() {}

  public func post(_ event: PointerEvent) {
    posted.append(event)
    if event.kind == .down { gestureStart = event.location }
    if event.kind == .up, let start = gestureStart {
      gestureStart = nil
      onGestureEnd?(start, event.location)
    }
  }

  public func warp(to location: CGPoint) { warps.append(location) }
}

@MainActor
public protocol ItemMoving: AnyObject {
  /// Drags `move.item` to its destination. `items` holds current frames. Returns false when the
  /// item or its anchor cannot be found.
  func perform(_ move: ItemMove, items: [MenuBarItem]) async -> Bool
}

/// Moves items by synthesizing a ⌘-drag, then puts the pointer back where the user had it.
public final class DragItemMover: ItemMoving {
  private let pointer: any PointerEventPosting
  private let eventInterval: Duration

  public init(pointer: any PointerEventPosting, eventInterval: Duration = .milliseconds(12)) {
    self.pointer = pointer
    self.eventInterval = eventInterval
  }

  public func perform(_ move: ItemMove, items: [MenuBarItem]) async -> Bool {
    guard let item = items.first(where: { $0.id == move.item }), item.isOnScreen,
      let end = DragGesture.dropPoint(for: move.destination, in: items)
    else { return false }
    let start = CGPoint(x: item.frame.midX, y: item.frame.midY)
    let restore = pointer.pointerLocation
    for event in DragGesture.events(from: start, to: end) {
      pointer.post(event)
      try? await Task.sleep(for: eventInterval)
    }
    pointer.warp(to: restore)
    return true
  }
}
