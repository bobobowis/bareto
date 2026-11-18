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

  @Test func closedCoversFromTheLeftmostItemToTheMarker() {
    let items = [item("a", x: 300), item("b", x: 340), marker, item("c", x: 430)]
    #expect(CurtainLayout.cover(items: items, state: .closed, alwaysHidden: false) == 300...400)
  }

  @Test func theMarkerAndWhatIsRightOfItAreNeverCovered() {
    let items = [item("a", x: 300), marker, item("c", x: 430)]
    let cover = CurtainLayout.cover(items: items, state: .closed, alwaysHidden: true)
    #expect(cover?.upperBound == marker.frame.minX)
  }

  @Test func nothingLeftOfTheMarkerMeansNoCover() {
    #expect(CurtainLayout.cover(items: [marker, item("c", x: 430)], state: .closed, alwaysHidden: false) == nil)
  }

  @Test func noMarkerMeansNoCover() {
    #expect(CurtainLayout.cover(items: [item("a", x: 300)], state: .closed, alwaysHidden: false) == nil)
  }

  @Test func anOverflowedMarkerMeansNoCover() {
    let lost = item(BaretoItems.hiddenMarker.key, x: 400, width: 20, own: true, onScreen: false)
    #expect(CurtainLayout.cover(items: [item("a", x: 300), lost], state: .closed, alwaysHidden: false) == nil)
  }

  @Test func overflowedItemsDoNotStretchTheCover() {
    let items = [item("gone", x: 0, onScreen: false), item("a", x: 300), marker]
    #expect(CurtainLayout.cover(items: items, state: .closed, alwaysHidden: false) == 300...400)
  }

  @Test func shownHiddenItemsLeaveNoCoverWithoutAnAlwaysHiddenSection() {
    let items = [item("a", x: 300), marker]
    #expect(CurtainLayout.cover(items: items, state: .hiddenShown, alwaysHidden: false) == nil)
    #expect(CurtainLayout.cover(items: items, state: .hiddenShown, alwaysHidden: true) == nil)
  }

  @Test func alwaysHiddenItemsStayCoveredTogetherWithTheirMarker() {
    let inner = item(BaretoItems.alwaysHiddenMarker.key, x: 330, width: 10, own: true)
    let items = [item("secret", x: 300), inner, item("b", x: 340), marker]
    #expect(CurtainLayout.cover(items: items, state: .hiddenShown, alwaysHidden: true) == 300...340)
    #expect(CurtainLayout.cover(items: items, state: .hiddenShown, alwaysHidden: false) == nil)
    #expect(CurtainLayout.cover(items: items, state: .closed, alwaysHidden: true) == 300...400)
  }

  @Test func anAlwaysHiddenMarkerWithNothingLeftOfItCoversNothing() {
    let inner = item(BaretoItems.alwaysHiddenMarker.key, x: 300, width: 10, own: true)
    let items = [inner, item("b", x: 340), marker]
    #expect(CurtainLayout.cover(items: items, state: .hiddenShown, alwaysHidden: true) == nil)
  }

  @Test func anAlwaysHiddenMarkerRightOfTheMarkerIsIgnored() {
    let inner = item(BaretoItems.alwaysHiddenMarker.key, x: 440, width: 10, own: true)
    let items = [item("a", x: 300), marker, inner]
    #expect(CurtainLayout.cover(items: items, state: .hiddenShown, alwaysHidden: true) == nil)
  }

  @Test func showingEverythingCoversNothing() {
    let inner = item(BaretoItems.alwaysHiddenMarker.key, x: 330, width: 10, own: true)
    let items = [item("secret", x: 300), inner, marker]
    #expect(CurtainLayout.cover(items: items, state: .allShown, alwaysHidden: true) == nil)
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
