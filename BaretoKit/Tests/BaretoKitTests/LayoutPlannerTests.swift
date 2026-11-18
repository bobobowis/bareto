import Testing

@testable import BaretoKit

private func id(_ key: String) -> MenuItemID { MenuItemID(bundleID: "com.example", key: key) }
private let hiddenDivider = BaretoItems.hiddenDivider
private let alwaysHiddenDivider = BaretoItems.alwaysHiddenDivider

@Suite struct BarLayoutTests {
  @Test func placeMovesAnItemBetweenSections() {
    var layout = BarLayout(shown: [id("a"), id("b")], hidden: [id("c")])
    layout.place(id("a"), in: .hidden, at: 0)
    #expect(layout.shown == [id("b")])
    #expect(layout.hidden == [id("a"), id("c")])
    #expect(layout.section(of: id("a")) == .hidden)
  }

  @Test func placeClampsTheIndexAndDefaultsToTheBoundary() {
    var layout = BarLayout(shown: [id("a")], hidden: [id("h")])
    layout.place(id("b"), in: .shown, at: 99)
    layout.place(id("c"), in: .shown)
    layout.place(id("d"), in: .shown, at: -4)
    #expect(layout.shown == [id("d"), id("c"), id("a"), id("b")])
    layout.place(id("e"), in: .hidden)
    #expect(layout.hidden == [id("h"), id("e")])
  }

  @Test func relinkRewritesIDs() {
    let layout = BarLayout(shown: [id("old")], hidden: [id("keep")])
    let relinked = layout.relinked([id("old"): id("new")])
    #expect(relinked.shown == [id("new")])
    #expect(relinked.hidden == [id("keep")])
  }
}

@Suite struct LayoutPlannerTests {
  @Test func baretosOwnIconIsNeverHidden() {
    let icon = BaretoItems.appIcon
    let current = [icon, id("a"), alwaysHiddenDivider, hiddenDivider, id("s")]
    let asked = BarLayout(shown: [id("s")], hidden: [id("a")], alwaysHidden: [icon])
    let target = LayoutPlanner.targetOrder(current: current, layout: asked)
    #expect(target == [alwaysHiddenDivider, id("a"), hiddenDivider, icon, id("s")])
    // Left where the user dragged it by mistake, it is brought back too.
    let kept = LayoutPlanner.targetOrder(current: current, layout: BarLayout(shown: [id("s")]))
    #expect(kept.firstIndex(of: icon)! > kept.firstIndex(of: hiddenDivider)!)
  }

  @Test func fillersSitBetweenTheirSectionAndItsDivider() {
    func filler(_ group: String, _ index: Int) -> MenuItemID {
      MenuItemID(bundleID: BaretoItems.bundleID, key: "filler.\(group).\(index)")
    }
    // "a" was dropped beside the divider and landed right of the fillers; one hidden filler
    // has strayed into the always-hidden group.
    let current = [
      filler("alwaysHidden", 1), filler("hidden", 1), alwaysHiddenDivider, filler("hidden", 2), id("a"),
      hiddenDivider, id("s"),
    ]
    let layout = BarLayout(shown: [id("s")], hidden: [id("a")], alwaysHidden: [])
    let target = LayoutPlanner.targetOrder(current: current, layout: layout)
    #expect(
      target == [
        filler("alwaysHidden", 1), alwaysHiddenDivider, id("a"), filler("hidden", 1), filler("hidden", 2),
        hiddenDivider, id("s"),
      ]
    )
    let moves = LayoutPlanner.moves(from: current, to: target)
    #expect(LayoutPlanner.apply(moves, to: current) == target)
    #expect(moves.count == 2)
  }

  @Test func targetOrderPutsSectionsAroundTheDividers() {
    let current = [alwaysHiddenDivider, hiddenDivider, id("a"), id("b"), id("c")]
    let layout = BarLayout(shown: [id("c")], hidden: [id("b")], alwaysHidden: [id("a")])
    let target = LayoutPlanner.targetOrder(current: current, layout: layout)
    #expect(target == [id("a"), alwaysHiddenDivider, id("b"), hiddenDivider, id("c")])
  }

  @Test func itemsMissingFromTheBarAreSkipped() {
    let current = [hiddenDivider, id("a")]
    let layout = BarLayout(shown: [id("a")], hidden: [id("gone")])
    #expect(LayoutPlanner.targetOrder(current: current, layout: layout) == [hiddenDivider, id("a")])
  }

  @Test func unmentionedItemsKeepTheirSectionAndNeighbour() {
    let current = [id("h1"), id("new-hidden"), hiddenDivider, id("s1"), id("new-shown"), id("s2")]
    let layout = BarLayout(shown: [id("s2"), id("s1")], hidden: [id("h1")])
    let target = LayoutPlanner.targetOrder(current: current, layout: layout)
    #expect(target == [id("h1"), id("new-hidden"), hiddenDivider, id("s2"), id("s1"), id("new-shown")])
  }

  @Test func anItemListedTwiceLandsInTheMostHiddenSection() {
    let current = [hiddenDivider, id("a")]
    let layout = BarLayout(shown: [id("a")], hidden: [id("a")])
    #expect(LayoutPlanner.targetOrder(current: current, layout: layout) == [id("a"), hiddenDivider])
  }

  @Test func noMovesWhenAlreadyInOrder() {
    let order = [id("a"), hiddenDivider, id("b")]
    #expect(LayoutPlanner.moves(from: order, to: order).isEmpty)
  }

  @Test func oneItemOutOfPlaceTakesOneMove() {
    let current = [id("a"), id("b"), id("c"), id("d")]
    let target = [id("b"), id("c"), id("d"), id("a")]
    let moves = LayoutPlanner.moves(from: current, to: target)
    #expect(moves == [ItemMove(item: id("a"), destination: .rightOf(id("d")))])
    #expect(LayoutPlanner.apply(moves, to: current) == target)
  }

  @Test func movingTheLeftmostItemAnchorsOnItsRightNeighbour() {
    let current = [id("a"), id("b"), id("c")]
    let target = [id("c"), id("a"), id("b")]
    let moves = LayoutPlanner.moves(from: current, to: target)
    #expect(moves == [ItemMove(item: id("c"), destination: .leftOf(id("a")))])
    #expect(LayoutPlanner.apply(moves, to: current) == target)
  }

  @Test func reversalMovesAllButOne() {
    let current = [id("a"), id("b"), id("c"), id("d")]
    let target = Array(current.reversed())
    let moves = LayoutPlanner.moves(from: current, to: target)
    #expect(moves.count == 3)
    #expect(LayoutPlanner.apply(moves, to: current) == target)
  }

  @Test func pinnedItemsNeverMove() {
    let current = [id("a"), id("clock"), id("b")]
    let target = [id("b"), id("a"), id("clock")]
    let moves = LayoutPlanner.moves(from: current, to: target, pinned: [id("clock")])
    #expect(!moves.contains { $0.item == id("clock") })
  }

  @Test(arguments: 0..<40) func randomPlansReachTheirTarget(seed: Int) {
    var generator = SeededGenerator(seed: UInt64(seed))
    let count = Int.random(in: 1...12, using: &generator)
    let current = (0..<count).map { id("i\($0)") }
    let target = current.shuffled(using: &generator)
    let moves = LayoutPlanner.moves(from: current, to: target)
    #expect(LayoutPlanner.apply(moves, to: current) == target)
    let longest = LayoutPlanner.longestIncreasingRun(current.map { target.firstIndex(of: $0)! }).count
    #expect(moves.count == count - longest)
  }

  @Test func longestIncreasingRunIsCorrect() {
    #expect(LayoutPlanner.longestIncreasingRun([]) == [])
    #expect(LayoutPlanner.longestIncreasingRun([3, 1, 2, 5, 4]).count == 3)
    #expect(LayoutPlanner.longestIncreasingRun([0, 1, 2]) == [0, 1, 2])
    #expect(LayoutPlanner.longestIncreasingRun([2, 1, 0]).count == 1)
  }
}

/// SplitMix64: a small deterministic generator so the random plans are repeatable.
struct SeededGenerator: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var value = state
    value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
    value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
    return value ^ (value >> 31)
  }
}
