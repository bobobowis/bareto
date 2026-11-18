import CoreGraphics
import Testing

@testable import BaretoKit

@Suite struct ItemIdentityTests {
  @Test func identifierWinsOverText() {
    let key = ItemIdentity.baseKey(identifier: "com.apple.menuextra.clock", label: "Clock", title: "10:41")
    #expect(key == "com.apple.menuextra.clock")
  }

  @Test func labelIsUsedWithoutIdentifier() {
    #expect(ItemIdentity.baseKey(identifier: nil, label: "Sync Status", title: nil) == "sync-status")
    #expect(ItemIdentity.baseKey(identifier: "  ", label: "Sync Status", title: nil) == "sync-status")
  }

  @Test func liveValuesDoNotChangeTheKey() {
    let morning = ItemIdentity.baseKey(identifier: nil, label: "Battery 82%", title: nil)
    let evening = ItemIdentity.baseKey(identifier: nil, label: "Battery 17%", title: nil)
    #expect(morning == evening)
    #expect(morning == "battery")
  }

  @Test func textMadeOnlyOfDigitsFallsThrough() {
    #expect(ItemIdentity.baseKey(identifier: nil, label: "42", title: "CPU") == "cpu")
    #expect(ItemIdentity.baseKey(identifier: nil, label: "42", title: "10:41") == "item")
    #expect(ItemIdentity.baseKey(identifier: nil, label: nil, title: nil) == "item")
  }

  @Test func duplicateKeysAreNumberedInBarOrder() {
    let raws = (0..<3).map { index in
      RawMenuItem(
        bundleID: "com.example.multi", ownerName: "Multi", pid: 7,
        frame: CGRect(x: index * 30, y: 0, width: 24, height: 24))
    }
    let ids = ItemIdentity.identify(raws).map(\.id.key)
    #expect(ids == ["item", "item#2", "item#3"])
  }

  @Test func sameKeyInDifferentAppsDoesNotCollide() {
    let raws = [
      RawMenuItem(bundleID: "com.a", ownerName: "A", pid: 1),
      RawMenuItem(bundleID: "com.b", ownerName: "B", pid: 2),
    ]
    #expect(ItemIdentity.identify(raws).map(\.id.key) == ["item", "item"])
  }

  @Test func titleFallsBackToOwnerName() {
    let raws = [
      RawMenuItem(bundleID: "com.a", ownerName: "Alpha", pid: 1, label: "  "),
      RawMenuItem(bundleID: "com.b", ownerName: "Beta", pid: 2, label: "Beta Status"),
      RawMenuItem(bundleID: "com.b", ownerName: "Beta", pid: 2, label: "Beta Sync, 3 files left"),
      RawMenuItem(bundleID: "com.c", ownerName: "Gamma", pid: 3, title: "menubarIcon"),
    ]
    #expect(ItemIdentity.identify(raws).map(\.title) == ["Alpha", "Beta Status", "Beta Sync", "Gamma"])
  }

  @Test func ownItemsThatCannotBeNamedCountAsStructure() {
    let raws = [RawMenuItem(bundleID: BaretoItems.bundleID, ownerName: "Bareto", pid: 9)]
    #expect(ItemIdentity.identify(raws).first?.baretoKind == .filler)
    #expect(SectionResolver.resolve(ItemIdentity.identify(raws)).shown.isEmpty)
  }

  @Test func ownItemsAreRecognized() {
    let raws = [
      RawMenuItem(
        bundleID: BaretoItems.bundleID, ownerName: "Bareto", pid: 9, identifier: BaretoItems.hiddenDivider.key),
      RawMenuItem(bundleID: BaretoItems.bundleID, ownerName: "Bareto", pid: 9, identifier: "filler.1"),
      RawMenuItem(bundleID: "com.other", ownerName: "Other", pid: 3, identifier: BaretoItems.hiddenDivider.key),
    ]
    let items = ItemIdentity.identify(raws)
    #expect(items.map(\.baretoKind) == [.hiddenDivider, .filler, nil])
    #expect(items[0].id == BaretoItems.hiddenDivider)
  }

  @Test func relinkMatchesASingleRenamedItem() {
    let old = MenuItemID(bundleID: "com.a", key: "old-name")
    let new = MenuItemID(bundleID: "com.a", key: "new-name")
    let stable = MenuItemID(bundleID: "com.a", key: "stable")
    #expect(ItemIdentity.relink(saved: [old, stable], live: [new, stable]) == [old: new])
  }

  @Test func relinkRefusesAmbiguousMatches() {
    let saved = [MenuItemID(bundleID: "com.a", key: "x"), MenuItemID(bundleID: "com.a", key: "y")]
    let live = [MenuItemID(bundleID: "com.a", key: "p"), MenuItemID(bundleID: "com.a", key: "q")]
    #expect(ItemIdentity.relink(saved: saved, live: live).isEmpty)
  }

  @Test func relinkNeverCrossesApps() {
    let saved = [MenuItemID(bundleID: "com.a", key: "x")]
    let live = [MenuItemID(bundleID: "com.b", key: "x2")]
    #expect(ItemIdentity.relink(saved: saved, live: live).isEmpty)
  }
}
