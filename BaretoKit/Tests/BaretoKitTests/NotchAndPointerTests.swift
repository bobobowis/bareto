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

  @Test func itemsUnderTheNotchOrOutOfTheBarAreBlocked() {
    var gone = makeItem("gone", x: 900)
    gone.isOnScreen = false
    let items = [makeItem("under", x: 700), makeItem("clear", x: 1200), makeItem("edge", x: 840), gone]
    let blocked = NotchGeometry.blockedItems(items, on: builtIn)
    #expect(blocked.map(\.id.key) == ["under", "edge", "gone"])
  }

  @Test func nothingIsBlockedByANotchOnADisplayWithoutOne() {
    #expect(NotchGeometry.blockedItems([makeItem("a", x: 700)], on: external).isEmpty)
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

@Suite struct PointerRevealTrackerTests {
  private let screens = [builtIn, external]
  private let inBar = CGPoint(x: 400, y: 10)
  private let below = CGPoint(x: 400, y: 300)

  @Test func enteringAndLeavingTheBarBracketsAnInteraction() {
    var tracker = PointerRevealTracker()
    #expect(tracker.handle(.moved(inBar), screens: screens) == [.interactionBegan])
    #expect(tracker.handle(.moved(CGPoint(x: 500, y: 12)), screens: screens).isEmpty)
    #expect(tracker.handle(.moved(below), screens: screens) == [.interactionEnded])
  }

  @Test func hoverRevealsOnlyAfterThePause() {
    var tracker = PointerRevealTracker(revealOnHover: true, hoverDelay: 0.3)
    #expect(tracker.handle(.moved(inBar), screens: screens) == [.interactionBegan, .startHoverTimer(0.3)])
    #expect(tracker.handle(.hoverTimerFired, screens: screens) == [.reveal])
    #expect(tracker.handle(.hoverTimerFired, screens: screens).isEmpty)
  }

  @Test func passingThroughTheBarCancelsTheHover() {
    var tracker = PointerRevealTracker(revealOnHover: true)
    _ = tracker.handle(.moved(inBar), screens: screens)
    #expect(tracker.handle(.moved(below), screens: screens) == [.cancelHoverTimer, .interactionEnded])
    #expect(tracker.handle(.hoverTimerFired, screens: screens).isEmpty)
  }

  @Test func scrollRevealsOnlyInTheBarAndOnlyWhenEnabled() {
    var enabled = PointerRevealTracker(revealOnScroll: true)
    #expect(enabled.handle(.scrolled(inBar, deltaY: -3), screens: screens) == [.reveal])
    #expect(enabled.handle(.scrolled(below, deltaY: -3), screens: screens).isEmpty)
    #expect(enabled.handle(.scrolled(inBar, deltaY: 0), screens: screens).isEmpty)
    var disabled = PointerRevealTracker()
    #expect(disabled.handle(.scrolled(inBar, deltaY: -3), screens: screens).isEmpty)
  }

  @Test func aClickInTheBarHoldsTheRevealUntilAClickElsewhere() {
    var tracker = PointerRevealTracker()
    _ = tracker.handle(.moved(inBar), screens: screens)
    #expect(tracker.handle(.pressed(inBar), screens: screens).isEmpty)
    // The pointer follows the menu down, out of the bar: still held.
    #expect(tracker.handle(.moved(below), screens: screens).isEmpty)
    #expect(tracker.isHoldingForMenu)
    #expect(tracker.handle(.pressed(below), screens: screens) == [.interactionEnded])
    #expect(!tracker.isHoldingForMenu)
  }

  @Test func clicksOutsideTheBarAreIgnoredWhenNothingIsHeld() {
    var tracker = PointerRevealTracker()
    #expect(tracker.handle(.pressed(below), screens: screens).isEmpty)
  }
}

@MainActor
@Suite struct ItemActivatorTests {
  private let hiddenDivider = BaretoItems.hiddenDivider
  private let alwaysHiddenDivider = BaretoItems.alwaysHiddenDivider
  private func id(_ key: String) -> MenuItemID { SimulatedBar.id(key) }

  private func make(
    _ order: [MenuItemID]
  ) -> (ItemActivator, SimulatedBar, RevealController, FakeSectionDividers) {
    let bar = SimulatedBar(order)
    let store = bar.makeStore()
    store.refresh()
    let dividers = FakeSectionDividers()
    let reveal = RevealController(dividers: dividers, timer: ManualRehideTimer(), settings: GeneralSettings())
    let activator = ItemActivator(
      store: store,
      accessibility: bar.accessibility,
      pointer: bar.pointer,
      reveal: reveal,
      settle: .zero,
      menuHold: .seconds(60)
    )
    return (activator, bar, reveal, dividers)
  }

  @Test func aShownItemIsPressedWithoutRevealing() async {
    let (activator, bar, reveal, _) = make([id("h"), hiddenDivider, id("s")])
    let outcome = await activator.activate(id("s"))
    #expect(outcome == .pressed)
    #expect(reveal.state == .collapsed)
    let press = bar.accessibility.performed.last
    #expect(press?.action == "AXPress")
    #expect(press?.pid == SimulatedBar.agentPID)
    #expect(press?.path == [0, 2, 0])
  }

  @Test func aHiddenItemIsRevealedFirst() async {
    let (activator, bar, reveal, _) = make([id("h"), hiddenDivider, id("s")])
    let outcome = await activator.activate(id("h"))
    #expect(outcome == .pressed)
    #expect(reveal.state == RevealState(hiddenShown: true))
    #expect(bar.accessibility.performed.last?.path == [0, 0, 0])
  }

  @Test func anAlwaysHiddenItemRevealsBothSections() async {
    let (activator, _, reveal, _) = make([id("ah"), alwaysHiddenDivider, id("h"), hiddenDivider, id("s")])
    _ = await activator.activate(id("ah"))
    #expect(reveal.state == RevealState(hiddenShown: true, alwaysHiddenShown: true))
  }

  @Test func theRevealIsHeldWhileTheMenuIsOpen() async {
    let (activator, _, reveal, _) = make([id("h"), hiddenDivider, id("s")])
    _ = await activator.activate(id("h"))
    reveal.send(.rehideTimerFired)
    #expect(reveal.state.hiddenShown)
    activator.endHold()
    reveal.send(.rehideTimerFired)
    #expect(reveal.state == .collapsed)
  }

  @Test func aRefusedPressFallsBackToAClickOnTheItem() async {
    let (activator, bar, _, _) = make([hiddenDivider, id("s")])
    bar.accessibility.performResult = false
    let outcome = await activator.activate(id("s"))
    #expect(outcome == .clicked)
    #expect(bar.pointer.posted.map(\.kind) == [.down, .up])
    #expect(bar.pointer.posted.allSatisfy { !$0.command })
    #expect(bar.pointer.warps.count == 1)
  }

  @Test func unknownItemsAreReported() async {
    let (activator, _, _, _) = make([hiddenDivider, id("s")])
    let outcome = await activator.activate(id("nope"))
    #expect(outcome == .notFound)
  }
}
