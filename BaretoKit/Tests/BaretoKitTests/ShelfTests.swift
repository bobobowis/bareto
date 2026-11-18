import CoreGraphics
import Foundation
import Testing

@testable import BaretoKit

private func item(_ key: String, app: String = "com.example") -> MenuBarItem {
  MenuBarItem(id: MenuItemID(bundleID: "\(app).\(key)", key: "item"), title: key, ownerName: key, pid: 1, frame: .zero)
}

@Suite struct ShelfLayoutTests {
  private let vpn = item("vpn")
  private let pass = item("pass")
  private let drive = item("drive")
  private let zoom = item("zoom")

  @Test func groupsComeFirstInTheirOwnOrderThenWhatIsLeft() {
    let work = ShelfGroup(name: "Work", members: [pass.id, vpn.id])
    let sections = ShelfLayout.sections(items: [vpn, drive, pass, zoom], groups: [work])
    #expect(sections.map(\.title) == ["Work", "Other"])
    #expect(sections[0].items.map(\.title) == ["pass", "vpn"])
    #expect(sections[1].items.map(\.title) == ["drive", "zoom"])
  }

  @Test func aGroupOnlyShowsItemsThatExistAndEmptyGroupsAreLeftOut() {
    let work = ShelfGroup(name: "Work", members: [pass.id, vpn.id])
    let sections = ShelfLayout.sections(items: [vpn], groups: [work, ShelfGroup(name: "Empty")])
    #expect(sections.map(\.title) == ["Work"])
    #expect(sections[0].items.map(\.title) == ["vpn"])
  }

  @Test func withoutGroupsThereIsOneUntitledBlock() {
    let sections = ShelfLayout.sections(items: [vpn, pass], groups: [])
    #expect(sections.count == 1)
    #expect(sections[0].title.isEmpty)
    #expect(ShelfLayout.sections(items: [], groups: [ShelfGroup(name: "Work")]).isEmpty)
  }

  @Test func anItemIsInOneGroupAtMost() {
    let work = ShelfGroup(name: "Work", members: [pass.id])
    let dev = ShelfGroup(name: "Dev")
    var groups = ShelfLayout.groups([work, dev], placing: pass.id, at: .group(dev.id))
    #expect(groups[0].members.isEmpty)
    #expect(groups[1].members == [pass.id])
    #expect(ShelfLayout.placement(of: pass.id, groups: groups) == .group(dev.id))
    groups = ShelfLayout.groups(groups, placing: pass.id, at: .ungrouped)
    #expect(groups.allSatisfy { $0.members.isEmpty })
    #expect(ShelfLayout.placement(of: pass.id, groups: groups) == .ungrouped)
  }

  @Test func iconsWrapIntoRows() {
    #expect(ShelfLayout.rows([1, 2, 3, 4, 5, 6, 7], columns: 3) == [[1, 2, 3], [4, 5, 6], [7]])
    #expect(ShelfLayout.rows([Int](), columns: 3).isEmpty)
  }
}

@MainActor
@Suite struct ShelfModelTests {
  @Test func everyOtherAppsItemIsListedAndBaretosOwnAreNot() {
    let bar = SimulatedBar([SimulatedBar.id("a"), BaretoItems.appIcon, SimulatedBar.id("b")])
    let store = bar.makeStore()
    store.refresh()
    let work = ShelfGroup(name: "Work", members: [SimulatedBar.id("b")])
    let model = ShelfModel(store: store) { ShelfSettings(groups: [work]) }
    model.reload()
    #expect(model.sections.map(\.title) == ["Work", "Other"])
    #expect(model.sections.flatMap(\.items).map(\.id.key) == ["b", "a"])
  }
}

@MainActor
@Suite struct ShelfItemOpenerTests {
  private func make() -> (ShelfItemOpener, SimulatedBar, MenuBarItemStore, () -> [MenuItemID]) {
    let bar = SimulatedBar([SimulatedBar.id("dropbox"), BaretoItems.appIcon, SimulatedBar.id("clock")])
    let store = bar.makeStore()
    store.refresh()
    var opened: [MenuItemID] = []
    let opener = ShelfItemOpener(store: store, accessibility: bar.accessibility) { opened.append($0) }
    return (opener, bar, store, { opened })
  }

  @Test func theMenuIsReadFromTheOwningAppAndAnEntryPressedThere() throws {
    let (opener, bar, store, _) = make()
    bar.accessibility.trees[SimulatedBar.appPID, default: [:]][.extrasMenuBar] = AXSnapshot(
      role: "AXMenuBar",
      children: [
        AXSnapshot(
          role: "AXMenuBarItem",
          identifier: "dropbox",
          children: [
            AXSnapshot(
              role: "AXMenu",
              children: [
                AXSnapshot(role: "AXMenuItem", title: "Pause Syncing"), AXSnapshot(role: "AXMenuItem", title: "Quit"),
              ]
            )
          ]
        )
      ]
    )
    let item = try #require(store.items.first { $0.id == SimulatedBar.id("dropbox") })
    let found = opener.entries(of: item)
    #expect(found.entries.map(\.title) == ["Pause Syncing", "Quit"])
    #expect(found.target.root == .extrasMenuBar)
  }

  @Test func anItemWithoutAReadableMenuHasNoEntries() throws {
    let (opener, _, store, _) = make()
    let item = try #require(store.items.first { $0.id == SimulatedBar.id("dropbox") })
    #expect(opener.entries(of: item).entries.isEmpty)
    #expect(opener.press(entry: 0) == false)
  }
}

@Suite struct ShelfConfigTests {
  @Test func versionSixFilesGainTheShelf() throws {
    var json: ConfigJSON = ["schemaVersion": 6]
    json = try ConfigMigrator.standard.migrate(json)
    #expect(json["schemaVersion"] as? Int == AppConfig.currentSchemaVersion)
    let shelf = try #require(json["shelf"] as? ConfigJSON)
    #expect(shelf["openOnIconClick"] as? Bool == true)
    #expect((shelf["groups"] as? [Any])?.isEmpty == true)
    #expect(shelf["hidesItems"] == nil)
  }

  @Test func versionSevenFilesKeepTheirGroups() throws {
    let group: ConfigJSON = ["id": UUID().uuidString, "name": "Work", "members": [Any]()]
    var json: ConfigJSON = ["schemaVersion": 7, "shelf": ["openOnIconClick": true, "groups": [group]]]
    json = try ConfigMigrator.standard.migrate(json)
    let shelf = try #require(json["shelf"] as? ConfigJSON)
    #expect((shelf["groups"] as? [ConfigJSON])?.first?["name"] as? String == "Work")
    #expect(shelf["hidesItems"] == nil)
  }

  @Test func groupsSurviveARoundTrip() throws {
    var config = AppConfig()
    config.shelf.groups = [ShelfGroup(name: "Work", members: [MenuItemID(bundleID: "com.a", key: "item")])]
    let decoded = try JSONDecoder().decode(AppConfig.self, from: JSONEncoder().encode(config))
    #expect(decoded.shelf == config.shelf)
  }
}
