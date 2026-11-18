import Foundation
import Testing

@testable import BaretoKit

@Suite struct CommandURLTests {
  private func parse(_ string: String) -> BaretoCommand? { URL(string: string).flatMap(CommandURL.parse) }

  @Test func profileLinks() {
    #expect(parse("bareto://profile/Focus") == .switchProfile("Focus"))
    #expect(parse("bareto://profile/On%20the%20Go") == .switchProfile("On the Go"))
    #expect(parse("bareto://profile?name=Gaming") == .switchProfile("Gaming"))
    #expect(parse("bareto://profile") == nil)
  }

  @Test func itemLinks() {
    #expect(parse("bareto://item/open?name=Dropbox") == .openItem("Dropbox"))
    #expect(parse("bareto://item/open?name=Sync%20Status") == .openItem("Sync Status"))
    // Bareto no longer moves items in or out of the bar.
    #expect(parse("bareto://item/show?name=Dropbox") == nil)
    #expect(parse("bareto://item/hide?name=Dropbox") == nil)
    #expect(parse("bareto://item/activate/Dropbox") == .openItem("Dropbox"))
    #expect(parse("bareto://item/explode?name=Dropbox") == nil)
    #expect(parse("bareto://item/open") == nil)
  }

  @Test func panelLinks() {
    #expect(parse("bareto://shelf") == .toggleShelf)
    #expect(parse("bareto://reveal") == nil)
    #expect(parse("bareto://hide") == nil)
    #expect(parse("bareto://secondary-bar") == .toggleSecondaryBar)
    #expect(parse("bareto://command-bar") == .showCommandBar)
  }

  @Test func focusAndSettingsLinks() {
    #expect(parse("bareto://focus?on=1") == .setFocus(true))
    #expect(parse("bareto://focus?on=TRUE") == .setFocus(true))
    #expect(parse("bareto://focus?on=0") == .setFocus(false))
    #expect(parse("bareto://focus") == nil)
    #expect(parse("bareto://settings") == .openSettings(pane: nil))
    #expect(parse("bareto://settings?pane=shelf") == .openSettings(pane: "shelf"))
  }

  @Test func otherSchemesAndUnknownHostsAreRejected() {
    #expect(parse("https://profile/Focus") == nil)
    #expect(parse("bareto://nonsense") == nil)
    #expect(parse("BARETO://Shelf") == .toggleShelf)
  }

  @Test func everyCommandRoundTripsThroughItsLink() throws {
    let commands: [BaretoCommand] = [
      .openItem("Dropbox"), .openItem("a&b=c"), .openItem("Über"),
      .switchProfile("On the Go"), .toggleShelf, .toggleSecondaryBar,
      .showCommandBar, .setFocus(true), .setFocus(false), .openSettings(pane: nil), .openSettings(pane: "triggers"),
    ]
    for command in commands {
      let url = try #require(CommandURL.url(for: command))
      #expect(CommandURL.parse(url) == command, "\(url) did not round-trip")
    }
  }
}

@Suite struct ItemNameMatcherTests {
  private let items = [
    MenuBarItem(
      id: MenuItemID(bundleID: "com.getdropbox.dropbox", key: "status"), title: "Sync Status", ownerName: "Dropbox",
      pid: 1, frame: .zero),
    MenuBarItem(
      id: MenuItemID(bundleID: "com.example.status", key: "item"), title: "Dropbox", ownerName: "Impostor", pid: 2,
      frame: .zero),
  ]

  @Test func titleBeatsAppName() {
    #expect(ItemNameMatcher.find("dropbox", in: items)?.ownerName == "Impostor")
    #expect(ItemNameMatcher.find(" Sync status ", in: items)?.ownerName == "Dropbox")
  }

  @Test func exactIDAndBundleIDAlsoMatch() {
    #expect(ItemNameMatcher.find("com.getdropbox.dropbox/status", in: items)?.title == "Sync Status")
    #expect(ItemNameMatcher.find("com.example.status", in: items)?.title == "Dropbox")
    #expect(ItemNameMatcher.find("Impostor", in: items)?.title == "Dropbox")
  }

  @Test func unknownNamesFindNothing() {
    #expect(ItemNameMatcher.find("Nope", in: items) == nil)
  }
}
