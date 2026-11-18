import CoreGraphics
import Foundation
import Testing

@testable import BaretoKit

@Suite("Curtain layout")
struct CurtainLayoutTests {
  private func item(_ key: String, x: CGFloat, width: CGFloat = 30, own: Bool = false, onScreen: Bool = true)
    -> MenuBarItem
  {
    MenuBarItem(
      id: MenuItemID(bundleID: own ? BaretoItems.bundleID : "com.example.\(key)", key: own ? key : "item"),
      title: key,
      ownerName: key,
      pid: 1,
      frame: CGRect(x: x, y: 0, width: width, height: 30),
      baretoKind: own ? .marker : nil,
      isOnScreen: onScreen
    )
  }

  private var marker: MenuBarItem { item(BaretoItems.hiddenMarker.key, x: 400, width: 20, own: true) }

  private func covers(
    _ items: [MenuBarItem], _ state: CurtainState = .closed, _ settings: CurtainSettings = CurtainSettings()
  ) -> [ClosedRange<CGFloat>] {
    CurtainLayout.covers(items: items, state: state, settings: settings)
  }

  @Test func pickedItemsAreCoveredWhereTheyStand() {
    let a = item("a", x: 300)
    let c = item("c", x: 360)
    let items = [a, item("b", x: 330), c, item("d", x: 390)]
    let settings = CurtainSettings(hidden: [a.id, c.id])
    #expect(covers(items, .closed, settings) == [300...330, 360...390])
    #expect(covers(items, .hiddenShown, settings).isEmpty)
  }

  @Test func neighboursShareOneCover() {
    let a = item("a", x: 300)
    let b = item("b", x: 330)
    let items = [a, b, item("c", x: 360)]
    #expect(covers(items, .closed, CurtainSettings(hidden: [b.id, a.id])) == [300...360])
  }

  @Test func alwaysHiddenPicksStayCoveredWhileTheRestShow() {
    let a = item("a", x: 300)
    let b = item("b", x: 330)
    let settings = CurtainSettings(hidden: [a.id], alwaysHiddenItems: [b.id])
    #expect(covers([a, b], .closed, settings) == [300...360])
    #expect(covers([a, b], .hiddenShown, settings) == [330...360])
    #expect(covers([a, b], .allShown, settings).isEmpty)
  }

  @Test func pickingAnItemAgainMovesItBetweenTheLists() {
    let a = item("a", x: 300)
    var settings = CurtainSettings()
    settings.place(a.id, at: .hidden)
    #expect(settings.placement(of: a.id) == .hidden)
    settings.place(a.id, at: .alwaysHidden)
    #expect(settings.hidden.isEmpty)
    #expect(settings.placement(of: a.id) == .alwaysHidden)
    settings.place(a.id, at: .shown)
    #expect(settings == CurtainSettings())
  }

  @Test func baretosIconAndTheMarkerAreNeverCovered() {
    let icon = MenuBarItem(
      id: BaretoItems.appIcon, title: "Bareto", ownerName: "Bareto", pid: 1,
      frame: CGRect(x: 300, y: 0, width: 30, height: 30), baretoKind: .appIcon)
    let settings = CurtainSettings(hidden: [icon.id, marker.id])
    #expect(covers([icon, marker], .closed, settings).isEmpty)
  }

  @Test func overflowedPicksHaveNoCover() {
    let gone = item("gone", x: 0, onScreen: false)
    #expect(covers([gone, item("a", x: 300)], .closed, CurtainSettings(hidden: [gone.id])).isEmpty)
  }

  @Test func everythingLeftOfTheMarkerIsCovered() {
    let items = [item("a", x: 300), item("b", x: 340), marker, item("c", x: 430)]
    #expect(covers(items) == [300...370])
  }

  @Test func nothingLeftOfTheMarkerMeansNoCover() {
    #expect(covers([marker, item("c", x: 430)]).isEmpty)
  }

  @Test func anOverflowedMarkerHidesNothingByPosition() {
    let lost = item(BaretoItems.hiddenMarker.key, x: 400, width: 20, own: true, onScreen: false)
    #expect(covers([item("a", x: 300), lost]).isEmpty)
  }

  @Test func alwaysHiddenItemsStayCoveredTogetherWithTheirMarker() {
    let inner = item(BaretoItems.alwaysHiddenMarker.key, x: 330, width: 10, own: true)
    let items = [item("secret", x: 300), inner, item("b", x: 340), marker]
    let withInner = CurtainSettings(alwaysHidden: true)
    #expect(covers(items, .hiddenShown, withInner) == [300...340])
    #expect(covers(items, .hiddenShown).isEmpty)
    #expect(covers(items, .closed, withInner) == [300...370])
    #expect(covers(items, .allShown, withInner).isEmpty)
  }

  @Test func anAlwaysHiddenMarkerWithNothingLeftOfItCoversNothing() {
    let inner = item(BaretoItems.alwaysHiddenMarker.key, x: 300, width: 10, own: true)
    let items = [inner, item("b", x: 340), marker]
    #expect(covers(items, .hiddenShown, CurtainSettings(alwaysHidden: true)).isEmpty)
  }

  @Test func anAlwaysHiddenMarkerRightOfTheMarkerIsIgnored() {
    let inner = item(BaretoItems.alwaysHiddenMarker.key, x: 440, width: 10, own: true)
    let items = [item("a", x: 300), marker, inner]
    #expect(covers(items, .hiddenShown, CurtainSettings(alwaysHidden: true)).isEmpty)
  }

  @Test func clicksStepThroughTheStates() {
    #expect(CurtainState.closed.toggled == .hiddenShown)
    #expect(CurtainState.hiddenShown.toggled == .closed)
    #expect(CurtainState.allShown.toggled == .closed)
    #expect(CurtainState.closed.toggledAll == .allShown)
    #expect(CurtainState.hiddenShown.toggledAll == .allShown)
    #expect(CurtainState.allShown.toggledAll == .closed)
  }

  @Test func markersAreBaretosOwnAndNeverListedAsItems() {
    #expect(BaretoItems.kind(forKey: BaretoItems.hiddenMarker.key) == .marker)
    #expect(BaretoItems.kind(forKey: BaretoItems.alwaysHiddenMarker.key) == .marker)
  }

  @Test func versionTenKeepsItsCurtainSettingsAndGainsEmptyPicks() throws {
    var old = try #require(
      JSONSerialization.jsonObject(with: JSONEncoder().encode(AppConfig())) as? ConfigJSON)
    old["schemaVersion"] = 10
    old["curtain"] = ["enabled": true, "alwaysHidden": true, "revealOnHover": true, "rehideDelay": 5] as ConfigJSON
    let migrated = try ConfigMigrator.standard.migrate(old)
    let config = try JSONDecoder().decode(AppConfig.self, from: JSONSerialization.data(withJSONObject: migrated))
    #expect(config.curtain == CurtainSettings(enabled: true, alwaysHidden: true, revealOnHover: true, rehideDelay: 5))
  }

  @Test func versionNineGainsTheCurtainSwitchedOff() throws {
    var old = try #require(
      JSONSerialization.jsonObject(with: JSONEncoder().encode(AppConfig())) as? ConfigJSON)
    old["schemaVersion"] = 9
    old.removeValue(forKey: "curtain")
    let migrated = try ConfigMigrator.standard.migrate(old)
    let config = try JSONDecoder().decode(AppConfig.self, from: JSONSerialization.data(withJSONObject: migrated))
    #expect(config.curtain == CurtainSettings())
    #expect(!config.curtain.enabled)
  }

  @Test func theLinkTogglesHiddenItems() throws {
    #expect(CommandURL.parse(try #require(URL(string: "bareto://hidden"))) == .toggleHidden)
    #expect(CommandURL.url(for: .toggleHidden)?.absoluteString == "bareto://hidden")
  }
}
