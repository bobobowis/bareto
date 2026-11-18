import CoreGraphics
import Testing

@testable import BaretoKit

private let builtIn = BarScreen(
  frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
  barHeight: 33,
  notch: CGRect(x: 663.5, y: 0, width: 185, height: 32)
)
private let external = BarScreen(frame: CGRect(x: -538, y: -1440, width: 2560, height: 1440), barHeight: 30)

@Suite struct NotchGeometryTests {
  @Test func notchIsTheGapBetweenTheAuxiliaryAreas() {
    let notch = NotchGeometry.notchRect(
      screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
      safeAreaTop: 32,
      leftWidth: 663.5,
      rightWidth: 663.5
    )
    #expect(notch == CGRect(x: 663.5, y: 0, width: 185, height: 32))
  }

  @Test func displaysWithoutANotchReportNone() {
    let frame = CGRect(x: 0, y: 0, width: 2560, height: 1440)
    #expect(NotchGeometry.notchRect(screenFrame: frame, safeAreaTop: 0, leftWidth: nil, rightWidth: nil) == nil)
    #expect(NotchGeometry.notchRect(screenFrame: frame, safeAreaTop: 32, leftWidth: nil, rightWidth: 600) == nil)
    #expect(NotchGeometry.notchRect(screenFrame: frame, safeAreaTop: 32, leftWidth: 1280, rightWidth: 1280) == nil)
  }

  @Test func notchFollowsTheScreenOrigin() {
    let notch = NotchGeometry.notchRect(
      screenFrame: CGRect(x: 2560, y: 100, width: 1512, height: 982),
      safeAreaTop: 32,
      leftWidth: 663.5,
      rightWidth: 663.5
    )
    #expect(notch?.origin == CGPoint(x: 3223.5, y: 100))
  }

  @Test func barHitTestingCoversEveryDisplay() {
    #expect(NotchGeometry.isInBar(CGPoint(x: 100, y: 10), screens: [builtIn, external]))
    #expect(NotchGeometry.isInBar(CGPoint(x: 0, y: -1430), screens: [builtIn, external]))
    #expect(!NotchGeometry.isInBar(CGPoint(x: 100, y: 40), screens: [builtIn, external]))
    #expect(NotchGeometry.screen(containing: CGPoint(x: 0, y: -1000), in: [builtIn, external]) == external)
  }
}

@Suite struct SecondaryBarGeometryTests {
  private let size = CGSize(width: 300, height: 40)

  @Test func panelSitsJustBelowTheBar() {
    let origin = SecondaryBarGeometry.origin(panelSize: size, screen: builtIn, placement: .center, anchorX: nil)
    #expect(origin.y == 33 + SecondaryBarGeometry.gap)
    #expect(origin.x == 606)
  }

  @Test func leftAndRightHugTheScreenEdges() {
    let left = SecondaryBarGeometry.origin(panelSize: size, screen: builtIn, placement: .left, anchorX: nil)
    let right = SecondaryBarGeometry.origin(panelSize: size, screen: builtIn, placement: .right, anchorX: nil)
    #expect(left.x == 8)
    #expect(right.x == 1204)
  }

  @Test func underIconRightAlignsToTheIconAndStaysOnScreen() {
    let normal = SecondaryBarGeometry.origin(panelSize: size, screen: builtIn, placement: .underIcon, anchorX: 900)
    #expect(normal.x == 600)
    let nearLeftEdge = SecondaryBarGeometry.origin(
      panelSize: size, screen: builtIn, placement: .underIcon, anchorX: 100)
    #expect(nearLeftEdge.x == 8)
    let wide = SecondaryBarGeometry.origin(
      panelSize: CGSize(width: 4000, height: 40), screen: builtIn, placement: .center, anchorX: nil)
    #expect(wide.x == 8)
  }

  @Test func placementUsesTheScreensOwnOrigin() {
    let origin = SecondaryBarGeometry.origin(panelSize: size, screen: external, placement: .left, anchorX: nil)
    #expect(origin == CGPoint(x: -530, y: -1440 + 30 + SecondaryBarGeometry.gap))
  }
}

@Suite struct PointerHoverTrackerTests {
  private let screens = [builtIn, external]
  private let inBar = CGPoint(x: 400, y: 10)
  private let below = CGPoint(x: 400, y: 300)

  @Test func restingInTheBarOpensOnlyAfterThePause() {
    var tracker = PointerHoverTracker(hoverDelay: 0.3)
    #expect(tracker.handle(.moved(inBar), screens: screens) == [.startHoverTimer(0.3)])
    #expect(tracker.handle(.moved(CGPoint(x: 500, y: 12)), screens: screens).isEmpty)
    #expect(tracker.handle(.hoverTimerFired, screens: screens) == [.open])
    #expect(tracker.handle(.hoverTimerFired, screens: screens).isEmpty)
  }

  @Test func passingThroughTheBarCancelsTheHover() {
    var tracker = PointerHoverTracker()
    _ = tracker.handle(.moved(inBar), screens: screens)
    #expect(tracker.handle(.moved(below), screens: screens) == [.cancelHoverTimer])
    #expect(tracker.handle(.hoverTimerFired, screens: screens).isEmpty)
  }

  @Test func leavingAfterItOpenedDoesNothing() {
    var tracker = PointerHoverTracker()
    _ = tracker.handle(.moved(inBar), screens: screens)
    _ = tracker.handle(.hoverTimerFired, screens: screens)
    #expect(tracker.handle(.moved(below), screens: screens).isEmpty)
  }
}

@MainActor
@Suite struct ItemActivatorTests {
  private func id(_ key: String) -> MenuItemID { SimulatedBar.id(key) }

  private func make(_ order: [MenuItemID]) -> (ItemActivator, SimulatedBar) {
    let bar = SimulatedBar(order)
    let store = bar.makeStore()
    store.refresh()
    return (ItemActivator(store: store, accessibility: bar.accessibility), bar)
  }

  @Test func anItemIsPressedInItsSlot() {
    let (activator, bar) = make([id("a"), id("s")])
    #expect(activator.activate(id("s")) == .pressed)
    let press = bar.accessibility.performed.last
    #expect(press?.action == "AXPress")
    #expect(press?.pid == SimulatedBar.agentPID)
    #expect(press?.path == [0, 1, 0])
  }

  @Test func aRefusedPressIsTriedInTheOwningAppAndThenReported() {
    let (activator, bar) = make([id("s")])
    bar.accessibility.performResult = false
    #expect(activator.activate(id("s")) == .failed)
    #expect(bar.accessibility.performed.last?.pid == SimulatedBar.appPID)
    #expect(bar.accessibility.performed.last?.root == .extrasMenuBar)
  }

  @Test func unknownItemsAreReported() {
    let (activator, _) = make([id("s")])
    #expect(activator.activate(id("nope")) == .notFound)
  }
}
