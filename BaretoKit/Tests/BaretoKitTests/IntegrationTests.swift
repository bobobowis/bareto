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
    #expect(parse("bareto://item/show?name=Dropbox") == .showItem("Dropbox"))
    #expect(parse("bareto://item/hide?name=Dropbox") == .hideItem("Dropbox"))
    #expect(parse("bareto://item/toggle?name=Sync%20Status") == .toggleItem("Sync Status"))
    #expect(parse("bareto://item/open?name=Dropbox") == .openItem("Dropbox"))
    #expect(parse("bareto://item/activate/Dropbox") == .openItem("Dropbox"))
    #expect(parse("bareto://item/explode?name=Dropbox") == nil)
    #expect(parse("bareto://item/show") == nil)
  }

  @Test func revealLinks() {
    #expect(parse("bareto://reveal") == .revealHidden)
    #expect(parse("bareto://reveal?all") == .revealAll)
    #expect(parse("bareto://hide") == .hideHidden)
    #expect(parse("bareto://toggle") == .toggleHidden)
    #expect(parse("bareto://secondary-bar") == .toggleSecondaryBar)
    #expect(parse("bareto://command-bar") == .showCommandBar)
  }

  @Test func focusAndSettingsLinks() {
    #expect(parse("bareto://focus?on=1") == .setFocus(true))
    #expect(parse("bareto://focus?on=TRUE") == .setFocus(true))
    #expect(parse("bareto://focus?on=0") == .setFocus(false))
    #expect(parse("bareto://focus") == nil)
    #expect(parse("bareto://settings") == .openSettings(pane: nil))
    #expect(parse("bareto://settings?pane=layout") == .openSettings(pane: "layout"))
  }

  @Test func otherSchemesAndUnknownHostsAreRejected() {
    #expect(parse("https://profile/Focus") == nil)
    #expect(parse("bareto://nonsense") == nil)
    #expect(parse("BARETO://Reveal") == .revealHidden)
  }

  @Test func everyCommandRoundTripsThroughItsLink() throws {
    let commands: [BaretoCommand] = [
      .showItem("Dropbox"), .hideItem("Sync Status"), .toggleItem("a&b=c"), .openItem("Über"),
      .switchProfile("On the Go"), .revealHidden, .revealAll, .hideHidden, .toggleHidden, .toggleSecondaryBar,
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
