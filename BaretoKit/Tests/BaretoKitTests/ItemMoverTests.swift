import CoreGraphics
import Testing

@testable import BaretoKit

private let hiddenDivider = BaretoItems.hiddenDivider
private let alwaysHiddenDivider = BaretoItems.alwaysHiddenDivider
private func id(_ key: String) -> MenuItemID { SimulatedBar.id(key) }

@Suite struct DragGestureTests {
  @Test func gestureIsACommandDragFromStartToEnd() {
    let events = DragGesture.events(from: CGPoint(x: 10, y: 5), to: CGPoint(x: 110, y: 5), steps: 4)
    #expect(events.first == PointerEvent(.move, at: CGPoint(x: 10, y: 5), command: false))
    #expect(events[1] == PointerEvent(.down, at: CGPoint(x: 10, y: 5), command: true))
    #expect(events.last == PointerEvent(.up, at: CGPoint(x: 110, y: 5), command: true))
    let drags = events.filter { $0.kind == .drag }
    #expect(drags.map(\.location.x) == [35, 60, 85, 110, 110])
    #expect(drags.allSatisfy { $0.command })
    #expect(events.filter { $0.kind == .down }.count == 1)
    #expect(events.filter { $0.kind == .up }.count == 1)
  }

  @Test func dropPointSitsOnTheWantedEdgeOfTheAnchor() {
    let anchor = makeItem("anchor", x: 400)
    #expect(DragGesture.dropPoint(for: .leftOf(anchor.id), in: [anchor])?.x == 400)
    #expect(DragGesture.dropPoint(for: .rightOf(anchor.id), in: [anchor])?.x == 424)
    #expect(DragGesture.dropPoint(for: .leftOf(id("missing")), in: [anchor]) == nil)
  }
}

@MainActor
@Suite struct DragItemMoverTests {
  @Test func aDragWaitsForTheOwnerToLetGoAndGivesUpIfTheyDoNot() async {
    let pointer = FakePointerEvents()
    pointer.secondsSinceUserInput = 0
    let mover = DragItemMover(pointer: pointer, eventInterval: .zero, quietWait: .milliseconds(300))
    let items = [
      MenuBarItem(
        id: SimulatedBar.id("a"), title: "a", ownerName: "", pid: 1, frame: CGRect(x: 0, y: 0, width: 30, height: 24)),
      MenuBarItem(
        id: SimulatedBar.id("b"), title: "b", ownerName: "", pid: 1, frame: CGRect(x: 30, y: 0, width: 30, height: 24)),
    ]
    let move = ItemMove(item: SimulatedBar.id("a"), destination: .rightOf(SimulatedBar.id("b")))
    #expect(await mover.perform(move, items: items) == false)
    #expect(pointer.posted.isEmpty)
    pointer.secondsSinceUserInput = 5
    #expect(await mover.perform(move, items: items))
    #expect(!pointer.posted.isEmpty)
  }

  @Test func moverDragsTheItemAndRestoresThePointer() async {
    let bar = SimulatedBar([id("a"), id("b"), id("c")])
    let store = bar.makeStore()
    store.refresh()
    let mover = DragItemMover(pointer: bar.pointer, eventInterval: .zero)
    let moved = await mover.perform(ItemMove(item: id("a"), destination: .rightOf(id("c"))), items: store.items)
    #expect(moved)
    #expect(bar.order == [id("b"), id("c"), id("a")])
    #expect(bar.pointer.warps == [CGPoint(x: 500, y: 500)])
  }

  @Test func moverRefusesUnknownOrOffScreenItems() async {
    let bar = SimulatedBar([id("a"), id("b")])
    let store = bar.makeStore()
    store.refresh()
    let mover = DragItemMover(pointer: bar.pointer, eventInterval: .zero)
    let missing = await mover.perform(ItemMove(item: id("zzz"), destination: .rightOf(id("a"))), items: store.items)
    #expect(!missing)
    var items = store.items
    items[0].isOnScreen = false
    let offScreen = await mover.perform(ItemMove(item: id("a"), destination: .rightOf(id("b"))), items: items)
    #expect(!offScreen)
    #expect(bar.pointer.posted.isEmpty)
  }
}

@MainActor
@Suite struct LayoutCoordinatorTests {
  private func make(_ order: [MenuItemID]) -> (SimulatedBar, MenuBarItemStore, LayoutCoordinator, RevealController) {
    let bar = SimulatedBar(order)
    let store = bar.makeStore()
    let reveal = RevealController(
      dividers: FakeSectionDividers(),
      timer: ManualRehideTimer(),
      settings: GeneralSettings(autoRehide: false)
    )
    let coordinator = LayoutCoordinator(
      store: store,
      mover: DragItemMover(pointer: bar.pointer, eventInterval: .zero),
      reveal: reveal,
      settle: .zero
    )
    return (bar, store, coordinator, reveal)
  }

  @Test func savedSectionsAreRestoredWhateverTheBarLooksLikeNow() async {
    // After a relaunch the divider came back in the wrong place: "a" was hidden and now looks
    // shown, "s" was shown and now looks hidden.
    let (bar, _, coordinator, _) = make([id("s"), BaretoItems.hiddenDivider, id("a"), BaretoItems.appIcon])
    let result = await coordinator.restore(hidden: [id("a")], alwaysHidden: [])
    #expect(result.succeeded)
    let divider = bar.order.firstIndex(of: BaretoItems.hiddenDivider)!
    #expect(bar.order.firstIndex(of: id("a"))! < divider)
    #expect(bar.order.firstIndex(of: id("s"))! > divider)
    #expect(bar.order.firstIndex(of: BaretoItems.appIcon)! > divider)
  }

  @Test func applyingALayoutRearrangesTheBar() async {
    let (bar, store, coordinator, _) = make([alwaysHiddenDivider, hiddenDivider, id("a"), id("b"), id("c"), id("d")])
    let layout = BarLayout(shown: [id("d"), id("a")], hidden: [id("c")], alwaysHidden: [id("b")])
    let result = await coordinator.apply(layout)
    #expect(result.succeeded)
    #expect(bar.order == [id("b"), alwaysHiddenDivider, id("c"), hiddenDivider, id("d"), id("a")])
    store.refresh()
    #expect(BarLayout(store.sections) == layout)
  }

  @Test func tenItemsCanBeHiddenInOnePass() async {
    let ten = (1...10).map { id("item\($0)") }
    let (bar, store, coordinator, _) = make([alwaysHiddenDivider, hiddenDivider] + ten + [id("keep")])
    let result = await coordinator.apply(BarLayout(shown: [id("keep")], hidden: ten))
    #expect(result.succeeded)
    #expect(result.moved == result.planned)
    store.refresh()
    #expect(store.sections.hidden.map(\.id) == ten)
    #expect(store.sections.shown.map(\.id) == [id("keep")])
    #expect(bar.order.firstIndex(of: hiddenDivider) == 11)
  }

  @Test func nothingMovesWhenTheBarAlreadyMatches() async {
    let (bar, _, coordinator, _) = make([id("h"), hiddenDivider, id("s")])
    let result = await coordinator.apply(BarLayout(shown: [id("s")], hidden: [id("h")]))
    #expect(result.planned == 0)
    #expect(bar.dragCount == 0)
  }

  @Test func aDragThatDoesNotLandIsRetried() async {
    let (bar, _, coordinator, _) = make([hiddenDivider, id("a"), id("b")])
    bar.dragsToIgnore = 1
    let result = await coordinator.apply(BarLayout(shown: [id("b")], hidden: [id("a")]))
    #expect(result.succeeded)
    #expect(bar.dragCount == 2)
    #expect(bar.order == [id("a"), hiddenDivider, id("b")])
  }

  @Test func anItemTheSystemWillNotMoveIsReportedNotLoopedOn() async {
    let (bar, _, coordinator, _) = make([hiddenDivider, id("a"), id("stuck"), id("b")])
    bar.stuck = [id("stuck")]
    let result = await coordinator.apply(BarLayout(shown: [id("a"), id("b")], hidden: [id("stuck")]))
    #expect(result.failed == [id("stuck")])
    #expect(bar.dragCount == 3)
  }

  @Test func revealStateIsRestoredAfterApplying() async {
    let (_, _, coordinator, reveal) = make([hiddenDivider, id("a"), id("b")])
    _ = await coordinator.apply(BarLayout(shown: [id("b")], hidden: [id("a")]))
    #expect(reveal.state == .collapsed)
    reveal.send(.showHidden)
    _ = await coordinator.apply(BarLayout(shown: [id("a"), id("b")]))
    #expect(reveal.state == RevealState(hiddenShown: true))
  }

  @Test func captureReadsTheLiveArrangement() async {
    let (_, _, coordinator, _) = make([id("x"), alwaysHiddenDivider, id("y"), hiddenDivider, id("z")])
    let layout = await coordinator.captureCurrentLayout()
    #expect(layout == BarLayout(shown: [id("z")], hidden: [id("y")], alwaysHidden: [id("x")]))
  }

  @Test func captureFailsWithoutDividers() async {
    let (_, _, coordinator, _) = make([id("x"), id("y")])
    let layout = await coordinator.captureCurrentLayout()
    #expect(layout == nil)
  }
}
