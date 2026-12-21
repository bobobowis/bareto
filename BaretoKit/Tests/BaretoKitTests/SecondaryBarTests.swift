import CoreGraphics
import Testing

@testable import BaretoKit

@MainActor
@Suite struct SecondaryBarModelTests {
  private func id(_ key: String) -> MenuItemID { SimulatedBar.id(key) }

  private final class Opened {
    var items: [MenuItemID] = []
  }

  private func make(_ order: [MenuItemID], groups: [ShelfGroup] = []) -> (SecondaryBarModel, Opened) {
    let store = SimulatedBar(order).makeStore()
    store.refresh()
    let opened = Opened()
    let model = SecondaryBarModel(store: store, groups: { groups }, open: { opened.items.append($0.id) })
    model.reload()
    return (model, opened)
  }

  @Test func listsEveryOtherAppsItemAndSkipsBaretosOwn() {
    let (model, _) = make([id("a"), id("b"), BaretoItems.appIcon, id("c")])
    #expect(model.items.map(\.id.key) == ["a", "b", "c"])
  }

  @Test func itemsComeGroupByGroupLikeTheShelf() {
    let groups = [ShelfGroup(name: "Work", members: [id("c"), id("a")])]
    let (model, _) = make([id("a"), id("b"), id("c")], groups: groups)
    #expect(model.items.map(\.id.key) == ["c", "a", "b"])
  }

  @Test func aGroupStripListsOnlyItsMembers() {
    let (model, _) = make([id("a"), id("b"), id("c")])
    model.restrictTo = [id("c"), id("gone"), id("a")]
    model.reload()
    #expect(model.items.map(\.id.key) == ["c", "a"])
  }

  @Test func selectionWrapsAround() {
    let (model, _) = make([id("a"), id("b"), id("c")])
    #expect(model.selectedItem?.id == id("a"))
    model.moveSelection(by: -1)
    #expect(model.selectedItem?.id == id("c"))
    model.moveSelection(by: 1)
    model.moveSelection(by: 1)
    #expect(model.selectedItem?.id == id("b"))
  }

  @Test func emptyBarHasNoSelection() {
    let (model, opened) = make([BaretoItems.appIcon])
    #expect(model.items.isEmpty)
    model.moveSelection(by: 1)
    #expect(model.selectedItem == nil)
    model.activateSelected()
    #expect(opened.items.isEmpty)
  }

  @Test func activatingOpensTheItemAndDismisses() {
    let (model, opened) = make([id("a"), id("b")])
    var dismissed = 0
    model.onDismiss = { dismissed += 1 }
    model.moveSelection(by: 1)
    model.activateSelected()
    #expect(opened.items == [id("b")])
    #expect(dismissed == 1)
  }

  @Test func selectionSurvivesAReloadWhenStillValid() {
    let (model, _) = make([id("a"), id("b")])
    model.moveSelection(by: 1)
    model.reload()
    #expect(model.selectedItem?.id == id("b"))
  }
}

@Suite struct IconClickActionTests {
  @Test func eachChoiceReadsBackAsItself() {
    var config = AppConfig()
    for action in IconClickAction.allCases {
      config.iconClickAction = action
      #expect(config.iconClickAction == action)
    }
  }

  @Test func choosingTheSecondaryBarTakesTheClickFromTheShelf() {
    var config = AppConfig()
    config.iconClickAction = .secondaryBar
    #expect(config.secondaryBar.showOnIconClick)
    #expect(!config.shelf.openOnIconClick)
  }

  @Test func versionTwelveKeepsAnOffBarClosed() throws {
    var json: ConfigJSON = [
      "schemaVersion": 12,
      "secondaryBar": ["enabled": false, "showOnHover": true, "showOnIconClick": true],
    ]
    ConfigMigrations.v12ToV13.apply(&json)
    let bar = try #require(json["secondaryBar"] as? ConfigJSON)
    #expect(bar["enabled"] == nil)
    #expect(bar["showOnHover"] as? Bool == false)
    #expect(bar["showOnIconClick"] as? Bool == false)
  }

  @Test func theShelfWinsOverAnOlderSecondaryBarFlag() {
    var config = AppConfig()
    config.shelf.openOnIconClick = true
    config.secondaryBar.showOnIconClick = true
    #expect(config.iconClickAction == .shelf)
  }
}
