import CoreGraphics
import Testing

@testable import BaretoKit

@MainActor
@Suite struct SecondaryBarModelTests {
  private let hiddenDivider = BaretoItems.hiddenDivider
  private let alwaysHiddenDivider = BaretoItems.alwaysHiddenDivider
  private func id(_ key: String) -> MenuItemID { SimulatedBar.id(key) }

  private func make(
    _ order: [MenuItemID],
    bar barSettings: SecondaryBarSettings = SecondaryBarSettings(),
    notch: NotchSettings = NotchSettings(),
    screen: BarScreen? = BarScreen(frame: CGRect(x: 0, y: 0, width: 1512, height: 982), barHeight: 33)
  ) -> (SecondaryBarModel, SimulatedBar, RevealController) {
    let simulated = SimulatedBar(order)
    let store = simulated.makeStore()
    store.refresh()
    let reveal = RevealController(
      dividers: FakeSectionDividers(), timer: ManualRehideTimer(), settings: GeneralSettings())
    let activator = ItemActivator(
      store: store, accessibility: simulated.accessibility, pointer: simulated.pointer, reveal: reveal,
      settle: .zero)
    let model = SecondaryBarModel(
      store: store, activator: activator, settings: { (barSettings, notch) }, screen: { screen })
    model.reload()
    return (model, simulated, reveal)
  }

  @Test func listsAlwaysHiddenThenHiddenAndSkipsBaretosOwnItems() {
    let (model, _, _) = make([
      id("ah"), alwaysHiddenDivider, id("h1"), id("h2"), hiddenDivider, id("s"), BaretoItems.appIcon,
    ])
    #expect(model.items.map(\.id.key) == ["ah", "h1", "h2"])
  }

  @Test func alwaysHiddenCanBeLeftOut() {
    let (model, _, _) = make(
      [id("ah"), alwaysHiddenDivider, id("h"), hiddenDivider, id("s")],
      bar: SecondaryBarSettings(includeAlwaysHidden: false)
    )
    #expect(model.items.map(\.id.key) == ["h"])
  }

  @Test func shownItemsUnderTheNotchAreOffered() {
    // Six 30 pt items end at x = 1512, so the first shown one sits at 1392..1422.
    let notched = BarScreen(
      frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
      barHeight: 33,
      notch: CGRect(x: 1380, y: 0, width: 30, height: 32)
    )
    let order = [id("h"), hiddenDivider, id("covered"), id("clear1"), id("clear2"), id("clear3")]
    let (model, _, _) = make(order, screen: notched)
    #expect(model.items.map(\.id.key) == ["h", "covered"])
    let (without, _, _) = make(order, notch: NotchSettings(showBlockedInSecondaryBar: false), screen: notched)
    #expect(without.items.map(\.id.key) == ["h"])
  }

  @Test func selectionWrapsAround() {
    let (model, _, _) = make([id("a"), id("b"), id("c"), hiddenDivider, id("s")])
    #expect(model.selectedItem?.id == id("a"))
    model.moveSelection(by: -1)
    #expect(model.selectedItem?.id == id("c"))
    model.moveSelection(by: 1)
    model.moveSelection(by: 1)
    #expect(model.selectedItem?.id == id("b"))
  }

  @Test func emptyBarHasNoSelection() async {
    let (model, _, _) = make([hiddenDivider, id("s")])
    #expect(model.items.isEmpty)
    model.moveSelection(by: 1)
    #expect(model.selectedItem == nil)
    let outcome = await model.activateSelected()
    #expect(outcome == nil)
  }

  @Test func activatingRevealsPressesAndDismisses() async {
    let (model, simulated, reveal) = make([id("a"), id("b"), hiddenDivider, id("s")])
    var dismissed = 0
    model.onDismiss = { dismissed += 1 }
    model.moveSelection(by: 1)
    let outcome = await model.activateSelected()
    #expect(outcome == .pressed)
    #expect(dismissed == 1)
    #expect(reveal.state.hiddenShown)
    #expect(simulated.accessibility.performed.last?.path == [0, 1, 0])
  }

  @Test func selectionSurvivesAReloadWhenStillValid() {
    let (model, _, _) = make([id("a"), id("b"), hiddenDivider, id("s")])
    model.moveSelection(by: 1)
    model.reload()
    #expect(model.selectedItem?.id == id("b"))
  }
}
