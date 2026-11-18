import Foundation
import Testing

@testable import BaretoKit

@Suite struct FuzzyMatcherTests {
  @Test func everyQueryCharacterMustAppearInOrder() {
    #expect(FuzzyMatcher.score(query: "wifi", candidate: "Wi-Fi") != nil)
    #expect(FuzzyMatcher.score(query: "ifw", candidate: "Wi-Fi") == nil)
    #expect(FuzzyMatcher.score(query: "wifix", candidate: "Wi-Fi") == nil)
  }

  @Test func emptyQueryMatchesEverything() {
    #expect(FuzzyMatcher.score(query: "", candidate: "Anything") == 0)
    #expect(FuzzyMatcher.score(query: "   ", candidate: "Anything") == 0)
  }

  @Test func caseAndAccentsAreIgnored() {
    #expect(FuzzyMatcher.score(query: "CAFE", candidate: "Café Timer") != nil)
    #expect(FuzzyMatcher.score(query: "é", candidate: "Energy") != nil)
  }

  @Test func wordStartsBeatScatteredLetters() throws {
    let initials = try #require(FuzzyMatcher.score(query: "wf", candidate: "Wi-Fi"))
    let scattered = try #require(FuzzyMatcher.score(query: "wf", candidate: "Workflow"))
    #expect(initials > scattered)
  }

  @Test func adjacentRunsBeatGaps() throws {
    let run = try #require(FuzzyMatcher.score(query: "blue", candidate: "Bluetooth"))
    let gaps = try #require(FuzzyMatcher.score(query: "blue", candidate: "Battery Level Utility Extra"))
    #expect(run > gaps)
  }

  @Test func exactMatchesRankFirst() {
    let ranked = FuzzyMatcher.rank(["Clock Settings", "Clock", "Calendar Lock"], query: "clock") { [$0] }
    #expect(ranked.first == "Clock")
    #expect(ranked.count == 3)
  }

  @Test func rankDropsNonMatchesAndKeepsOrderOnTies() {
    #expect(FuzzyMatcher.rank(["Alpha", "Beta", "Gamma"], query: "zz") { [$0] }.isEmpty)
    #expect(FuzzyMatcher.rank(["Beta", "Alpha"], query: "") { [$0] } == ["Beta", "Alpha"])
    #expect(FuzzyMatcher.rank(["ab x", "ab y"], query: "ab") { [$0] } == ["ab x", "ab y"])
  }

  @Test func anyOfSeveralTextsCanMatch() {
    struct Entry: Equatable { var title: String; var owner: String }
    let entries = [Entry(title: "Status", owner: "Dropbox"), Entry(title: "Status", owner: "Tailscale")]
    let ranked = FuzzyMatcher.rank(entries, query: "tail") { [$0.title, $0.owner] }
    #expect(ranked == [entries[1]])
  }
}

@MainActor
@Suite struct ClipboardHistoryTests {
  @Test func newCopiesAreRecordedNewestFirst() {
    let pasteboard = FakePasteboard()
    let history = ClipboardHistory(pasteboard: pasteboard)
    pasteboard.copy("first")
    history.poll()
    pasteboard.copy("second")
    history.poll()
    #expect(history.entries.map(\.text) == ["second", "first"])
  }

  @Test func whatWasOnThePasteboardBeforeStartingIsNotRecorded() {
    let pasteboard = FakePasteboard()
    pasteboard.copy("already there")
    let history = ClipboardHistory(pasteboard: pasteboard)
    history.poll()
    #expect(history.entries.isEmpty)
  }

  @Test func pollingWithoutAChangeDoesNothing() {
    let pasteboard = FakePasteboard()
    let history = ClipboardHistory(pasteboard: pasteboard)
    pasteboard.copy("once")
    history.poll()
    history.poll()
    #expect(history.entries.count == 1)
  }

  @Test func concealedAndTransientContentIsNeverRecorded() {
    let pasteboard = FakePasteboard()
    let history = ClipboardHistory(pasteboard: pasteboard)
    pasteboard.copy("hunter2", types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"])
    history.poll()
    pasteboard.copy("temp", types: ["public.utf8-plain-text", "org.nspasteboard.TransientType"])
    history.poll()
    #expect(history.entries.isEmpty)
  }

  @Test func repeatsMoveToTheTopInsteadOfDuplicating() {
    let pasteboard = FakePasteboard()
    let history = ClipboardHistory(pasteboard: pasteboard)
    for text in ["a", "b", "a"] {
      pasteboard.copy(text)
      history.poll()
    }
    #expect(history.entries.map(\.text) == ["a", "b"])
  }

  @Test func theLimitDropsTheOldest() {
    let pasteboard = FakePasteboard()
    let history = ClipboardHistory(pasteboard: pasteboard, limit: 2)
    for text in ["a", "b", "c"] {
      pasteboard.copy(text)
      history.poll()
    }
    #expect(history.entries.map(\.text) == ["c", "b"])
    history.setLimit(1)
    #expect(history.entries.map(\.text) == ["c"])
  }

  @Test func blankAndHugeCopiesAreSkipped() {
    let pasteboard = FakePasteboard()
    let history = ClipboardHistory(pasteboard: pasteboard)
    pasteboard.copy("   \n")
    history.poll()
    pasteboard.copy(String(repeating: "x", count: ClipboardHistory.maxEntryLength + 1))
    history.poll()
    #expect(history.entries.isEmpty)
  }

  @Test func pastingAnEntryDoesNotRecordItTwice() {
    let pasteboard = FakePasteboard()
    let history = ClipboardHistory(pasteboard: pasteboard)
    pasteboard.copy("old")
    history.poll()
    pasteboard.copy("new")
    history.poll()
    history.copyToPasteboard(history.entries[1])
    history.poll()
    #expect(pasteboard.string() == "old")
    #expect(history.entries.map(\.text) == ["old", "new"])
  }

  @Test func stoppingCanClear() {
    let pasteboard = FakePasteboard()
    let history = ClipboardHistory(pasteboard: pasteboard)
    pasteboard.copy("secret-ish")
    history.poll()
    history.start()
    #expect(history.isRunning)
    history.stop(clearing: true)
    #expect(!history.isRunning)
    #expect(history.entries.isEmpty)
  }
}

@Suite struct MenuContentsReaderTests {
  @Test func menuEntriesAreFlattenedWithTheirPaths() {
    let menu = AXSnapshot(
      role: "AXMenu",
      children: [
        AXSnapshot(role: "AXMenuItem", title: "Pause Syncing"),
        AXSnapshot(role: "AXMenuItem", title: ""),
        AXSnapshot(
          role: "AXMenuItem",
          title: "Export",
          children: [AXSnapshot(role: "AXMenu", children: [AXSnapshot(role: "AXMenuItem", title: "PDF")])]
        ),
        AXSnapshot(role: "AXMenuItem", title: "Quit"),
      ]
    )
    let item = AXSnapshot(role: "AXMenuBarItem", children: [menu])
    let entries = MenuContentsReader.entries(in: item)
    #expect(entries.map(\.title) == ["Pause Syncing", "Export ▸ PDF", "Quit"])
    #expect(entries.map(\.path) == [[0, 0], [0, 2, 0, 0], [0, 3]])
  }

  @Test func anItemWithoutAnOpenMenuHasNoEntries() {
    #expect(MenuContentsReader.entries(in: AXSnapshot(role: "AXMenuBarItem")).isEmpty)
  }
}

@MainActor
@Suite struct CommandBarModelTests {
  private func id(_ key: String) -> MenuItemID { SimulatedBar.id(key) }

  @MainActor
  final class Recorder {
    var activated: [MenuItemID] = []
    var profiles: [UUID] = []
    var actions: [CommandBarAction] = []
    var pastes = 0
    var dismissals = 0
  }

  private func make(
    clipboardEnabled: Bool = true
  ) -> (CommandBarModel, Recorder, SimulatedBar, ClipboardHistory, FakePasteboard, [Profile]) {
    let bar = SimulatedBar([id("dropbox"), id("tailscale"), BaretoItems.hiddenDivider, id("clock")])
    let store = bar.makeStore()
    store.refresh()
    let pasteboard = FakePasteboard()
    let clipboard = ClipboardHistory(pasteboard: pasteboard)
    let profiles = [Profile(name: "Working"), Profile(name: "Focus")]
    let recorder = Recorder()
    let model = CommandBarModel(
      store: store,
      accessibility: bar.accessibility,
      clipboard: clipboard,
      profiles: { profiles },
      clipboardEnabled: { clipboardEnabled },
      handlers: .init(
        activateItem: { recorder.activated.append($0) },
        switchProfile: { recorder.profiles.append($0) },
        perform: { recorder.actions.append($0) },
        paste: { recorder.pastes += 1 },
        dismiss: { recorder.dismissals += 1 }
      ),
      menuSettle: .zero
    )
    model.reset()
    return (model, recorder, bar, clipboard, pasteboard, profiles)
  }

  @Test func anEmptyQueryListsEverythingInSectionOrder() {
    let (model, _, _, _, _, _) = make()
    let sections = model.results.map(\.section)
    #expect(sections.filter { $0 == .items }.count == 3)
    #expect(sections.filter { $0 == .profiles }.count == 2)
    #expect(sections.filter { $0 == .actions }.count == CommandBarAction.allCases.count)
    #expect(
      sections
        == sections.sorted {
          CommandBarSection.allCases.firstIndex(of: $0)! < CommandBarSection.allCases.firstIndex(of: $1)!
        })
    #expect(!model.results.contains { $0.title.contains("divider") })
  }

  @Test func typingFiltersAcrossSections() {
    let (model, _, _, _, _, _) = make()
    model.query = "foc"
    #expect(model.results.map(\.title) == ["Focus"])
    model.query = "settings"
    #expect(model.results.first?.kind == .action(.openSettings))
  }

  @Test func returnOnAnItemDismissesAndActivatesIt() async {
    let (model, recorder, _, _, _, _) = make()
    model.moveSelection(by: 1)
    await model.runSelected()
    #expect(recorder.dismissals == 1)
    #expect(recorder.activated == [id("tailscale")])
  }

  @Test func selectionWrapsAndResetsWhenTheQueryChanges() {
    let (model, _, _, _, _, _) = make()
    model.moveSelection(by: -1)
    #expect(model.selectedIndex == model.results.count - 1)
    model.query = "o"
    #expect(model.selectedIndex == 0)
  }

  @Test func quickPickRunsTheNthResult() async {
    let (model, recorder, _, _, _, _) = make()
    model.query = "profile"
    await model.runQuickPick(2)
    #expect(recorder.profiles.count == 1)
    await model.runQuickPick(9)
    #expect(recorder.profiles.count == 1)
  }

  @Test func actionsAreForwarded() async {
    let (model, recorder, _, _, _, _) = make()
    model.query = "secondary"
    await model.runSelected()
    #expect(recorder.actions == [.toggleSecondaryBar])
  }

  @Test func clipboardEntriesAreSearchableAndPaste() async {
    let (model, recorder, _, clipboard, pasteboard, _) = make()
    pasteboard.copy("the quick brown fox")
    clipboard.poll()
    pasteboard.copy("something else")
    clipboard.poll()
    model.query = "brown"
    #expect(model.results.map(\.section) == [.clipboard])
    await model.runSelected()
    #expect(pasteboard.string() == "the quick brown fox")
    #expect(recorder.pastes == 1)
    #expect(recorder.dismissals == 1)
  }

  @Test func clipboardIsAbsentWhenSwitchedOff() {
    let (model, _, _, clipboard, pasteboard, _) = make(clipboardEnabled: false)
    pasteboard.copy("private")
    clipboard.poll()
    model.reset()
    #expect(!model.results.contains { $0.section == .clipboard })
  }

  @Test func longClipboardTextIsShortenedToOneLine() {
    let preview = CommandBarModel.preview("line one\nline two " + String(repeating: "x", count: 200))
    #expect(!preview.contains("\n"))
    #expect(preview.hasSuffix("…"))
    #expect(preview.count == CommandBarModel.clipboardPreviewLength + 1)
  }

  @Test func drillingInListsTheItemsMenuAndRunsAnEntry() async {
    let (model, recorder, bar, _, _, _) = make()
    // The menu hangs off the item in its app's own extras bar and can be read without opening it.
    func extra(_ identifier: String, entries: [String]) -> AXSnapshot {
      AXSnapshot(
        role: "AXMenuBarItem",
        identifier: identifier,
        children: [AXSnapshot(role: "AXMenu", children: entries.map { AXSnapshot(role: "AXMenuItem", title: $0) })]
      )
    }
    bar.accessibility.trees[SimulatedBar.appPID, default: [:]][.extrasMenuBar] = AXSnapshot(
      role: "AXMenuBar",
      children: [extra("tailscale", entries: ["Exit Node"]), extra("dropbox", entries: ["Pause Syncing", "Quit"])]
    )

    await model.drillIntoSelected()
    #expect(recorder.activated.isEmpty)
    #expect(model.drilledItem != nil)
    #expect(model.results.map(\.title) == ["Pause Syncing", "Quit"])
    model.query = "qu"
    #expect(model.results.map(\.title) == ["Quit"])
    await model.runSelected()
    let press = bar.accessibility.performed.last
    #expect(press?.pid == SimulatedBar.appPID)
    #expect(press?.root == .extrasMenuBar)
    #expect(press?.path == [1, 0, 1])
    #expect(recorder.dismissals == 1)
  }

  @Test func anItemWithNoReadableMenuIsOpenedFirst() async {
    let (model, recorder, _, _, _, _) = make()
    await model.drillIntoSelected()
    #expect(recorder.activated.count == 1)
    #expect(model.drilledItem == nil)
  }

  @Test func leavingAMenuReturnsToTheFullList() async {
    let (model, _, _, _, _, _) = make()
    #expect(!model.leaveMenu())
    await model.drillIntoSelected()
    // The simulated item has no menu, so nothing was drilled into.
    #expect(model.drilledItem == nil)
  }
}
