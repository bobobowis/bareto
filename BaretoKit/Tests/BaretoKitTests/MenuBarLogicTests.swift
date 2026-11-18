import CoreGraphics
import Foundation
import Testing

@testable import BaretoKit

func makeItem(
  _ key: String,
  bundle: String = "com.example.app",
  x: CGFloat = 0,
  kind: BaretoItemKind? = nil
) -> MenuBarItem {
  MenuBarItem(
    id: MenuItemID(bundleID: kind == nil ? bundle : BaretoItems.bundleID, key: key),
    title: key,
    ownerName: bundle,
    pid: 1,
    frame: CGRect(x: x, y: 0, width: 24, height: 24),
    baretoKind: kind
  )
}

let hiddenDividerItem = makeItem(BaretoItems.hiddenDivider.key, kind: .hiddenDivider)
let alwaysHiddenDividerItem = makeItem(BaretoItems.alwaysHiddenDivider.key, kind: .alwaysHiddenDivider)

@Suite struct SectionResolverTests {
  @Test func withoutDividersEverythingIsShown() {
    let result = SectionResolver.resolve([makeItem("a"), makeItem("b")])
    #expect(result.shown.map(\.id.key) == ["a", "b"])
    #expect(result.hidden.isEmpty)
    #expect(result.alwaysHidden.isEmpty)
  }

  @Test func itemsSplitAroundBothDividers() {
    let items = [
      makeItem("ah1"), makeItem("ah2"), alwaysHiddenDividerItem,
      makeItem("h1"), hiddenDividerItem,
      makeItem("s1"), makeItem("s2"),
    ]
    let result = SectionResolver.resolve(items)
    #expect(result.alwaysHidden.map(\.id.key) == ["ah1", "ah2"])
    #expect(result.hidden.map(\.id.key) == ["h1"])
    #expect(result.shown.map(\.id.key) == ["s1", "s2"])
  }

  @Test func onlyHiddenDividerMeansNoAlwaysHiddenSection() {
    let result = SectionResolver.resolve([makeItem("h"), hiddenDividerItem, makeItem("s")])
    #expect(result.hidden.map(\.id.key) == ["h"])
    #expect(result.alwaysHidden.isEmpty)
  }

  @Test func misplacedAlwaysHiddenDividerIsIgnored() {
    // Dragged to the right of the hidden divider: it no longer bounds a section.
    let items = [makeItem("h"), hiddenDividerItem, makeItem("s1"), alwaysHiddenDividerItem, makeItem("s2")]
    let result = SectionResolver.resolve(items)
    #expect(result.hidden.map(\.id.key) == ["h"])
    #expect(result.shown.map(\.id.key) == ["s1", "s2"])
    #expect(result.alwaysHidden.isEmpty)
  }

  @Test func fillersAndDividersBelongToNoSection() {
    let items = [
      makeItem("filler.1", kind: .filler), makeItem("h"), hiddenDividerItem, makeItem("icon", kind: .appIcon),
    ]
    let result = SectionResolver.resolve(items)
    #expect(result.hidden.map(\.id.key) == ["h"])
    #expect(result.shown.map(\.id.key) == ["icon"])
  }

  @Test func sectionLookupByID() {
    let result = SectionResolver.resolve([makeItem("h"), hiddenDividerItem, makeItem("s")])
    #expect(result.section(of: MenuItemID(bundleID: "com.example.app", key: "h")) == .hidden)
    #expect(result.section(of: MenuItemID(bundleID: "com.example.app", key: "s")) == .shown)
    #expect(result.section(of: MenuItemID(bundleID: "com.example.app", key: "missing")) == nil)
  }

  @Test func sortingUsesHorizontalPosition() {
    let sorted = SectionResolver.sortedByPosition([makeItem("b", x: 200), makeItem("a", x: 10)])
    #expect(sorted.map(\.id.key) == ["a", "b"])
  }
}

@Suite struct DividerLengthPlannerTests {
  @Test func strategyFollowsSystemVersion() {
    #expect(HidingStrategy.forSystem(majorVersion: 14) == .pushOffScreen)
    #expect(HidingStrategy.forSystem(majorVersion: 26) == .pushOffScreen)
    #expect(HidingStrategy.forSystem(majorVersion: 27) == .overflow)
  }

  @Test func overflowCapStaysUnderHalfTheNarrowestDisplay() {
    // Observed on a 1728 pt display: 848 hides, 849 does not (848 + 16 == 1728 / 2).
    #expect(DividerLengthPlanner.overflowCap(displayWidths: [1728]) == 848)
    #expect(DividerLengthPlanner.overflowCap(displayWidths: [2560, 1512]) == 740)
  }

  @Test func overflowCapNeverDropsBelowTheRevealedLength() {
    #expect(DividerLengthPlanner.overflowCap(displayWidths: []) == DividerLengthPlanner.revealedLength)
    #expect(DividerLengthPlanner.overflowCap(displayWidths: [20]) == DividerLengthPlanner.revealedLength)
  }

  @Test func pushOffScreenUsesOneHugeLength() {
    #expect(DividerLengthPlanner.collapsedLength(strategy: .pushOffScreen, displayWidths: [1512]) == 10_000)
    #expect(DividerLengthPlanner.steps(from: 12, to: 10_000, strategy: .pushOffScreen) == [10_000])
  }

  @Test func overflowGrowthIsRamped() {
    let steps = DividerLengthPlanner.steps(from: 12, to: 140, strategy: .overflow)
    #expect(steps == [52, 92, 132, 140])
    let deltas = zip([12] + steps, steps).map { $1 - $0 }
    #expect(deltas.allSatisfy { $0 <= DividerLengthPlanner.overflowGrowthStep })
  }

  @Test func shrinkingIsASingleStep() {
    #expect(DividerLengthPlanner.steps(from: 740, to: 12, strategy: .overflow) == [12])
  }

  @Test func fillersCoverRoomBeyondOneDivider() {
    #expect(DividerLengthPlanner.fillerCount(strategy: .pushOffScreen, displayWidths: [2560]) == 0)
    #expect(DividerLengthPlanner.fillerCount(strategy: .overflow, displayWidths: [1512]) == 1)
    #expect(DividerLengthPlanner.fillerCount(strategy: .overflow, displayWidths: [1512, 2560]) == 3)
    #expect(DividerLengthPlanner.fillerCount(strategy: .overflow, displayWidths: []) == 0)
  }
}

@Suite struct RevealMachineTests {
  @Test func toggleShowsThenHides() {
    var machine = RevealMachine(autoRehide: true, delay: 5)
    #expect(
      machine.handle(.toggleHidden) == [.apply(RevealState(hiddenShown: true)), .scheduleRehide(after: 5)]
    )
    #expect(machine.handle(.toggleHidden) == [.apply(.collapsed), .cancelRehide])
  }

  @Test func noRehideWhenDisabled() {
    var machine = RevealMachine(autoRehide: false)
    #expect(machine.handle(.toggleHidden) == [.apply(RevealState(hiddenShown: true))])
  }

  @Test func timerHidesEverything() {
    var machine = RevealMachine()
    _ = machine.handle(.toggleAlwaysHidden)
    #expect(machine.state == RevealState(hiddenShown: true, alwaysHiddenShown: true))
    #expect(machine.handle(.rehideTimerFired) == [.apply(.collapsed), .cancelRehide])
  }

  @Test func timerIsIgnoredWhileInteracting() {
    var machine = RevealMachine(delay: 3)
    _ = machine.handle(.toggleHidden)
    #expect(machine.handle(.interactionBegan) == [.cancelRehide])
    #expect(machine.handle(.rehideTimerFired).isEmpty)
    #expect(machine.state.hiddenShown)
    #expect(machine.handle(.interactionEnded) == [.scheduleRehide(after: 3)])
  }

  @Test func interactionWhileCollapsedDoesNothing() {
    var machine = RevealMachine()
    #expect(machine.handle(.interactionBegan).isEmpty)
    #expect(machine.handle(.interactionEnded).isEmpty)
    #expect(machine.handle(.rehideTimerFired).isEmpty)
  }

  @Test func alwaysHiddenShowsOnlyAlongsideHidden() {
    var machine = RevealMachine(autoRehide: false)
    #expect(
      machine.handle(.toggleAlwaysHidden) == [.apply(RevealState(hiddenShown: true, alwaysHiddenShown: true))]
    )
    #expect(machine.handle(.toggleAlwaysHidden) == [.apply(RevealState(hiddenShown: true))])
  }

  @Test func toggleFromAlwaysHiddenCollapsesBoth() {
    var machine = RevealMachine(autoRehide: false)
    _ = machine.handle(.toggleAlwaysHidden)
    #expect(machine.handle(.toggleHidden) == [.apply(.collapsed), .cancelRehide])
  }

  @Test func showHiddenIsIdempotentButRestartsTheTimer() {
    var machine = RevealMachine(delay: 2)
    _ = machine.handle(.showHidden)
    #expect(machine.handle(.showHidden) == [.scheduleRehide(after: 2)])
  }

  @Test func settingsChangeReschedulesOrCancels() {
    var machine = RevealMachine(autoRehide: true, delay: 10)
    _ = machine.handle(.toggleHidden)
    #expect(machine.handle(.settingsChanged(autoRehide: true, delay: 4)) == [.scheduleRehide(after: 4)])
    #expect(machine.handle(.settingsChanged(autoRehide: false, delay: 4)) == [.cancelRehide])
    #expect(machine.handle(.hideAll) == [.apply(.collapsed), .cancelRehide])
    #expect(machine.handle(.settingsChanged(autoRehide: true, delay: 4)).isEmpty)
  }
}
