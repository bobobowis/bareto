import AppKit

/// Bareto's own icon in the menu bar. A plain click reveals or hides the hidden section;
/// a right-click or Control-click opens the menu.
@MainActor
final class AppStatusItemController: NSObject, NSMenuDelegate {
  struct Actions {
    var toggleHidden: () -> Void
    var toggleAlwaysHidden: () -> Void
    var openSettings: () -> Void
    var checkForUpdates: (() -> Void)?
    var quit: () -> Void
  }

  private let statusItem: NSStatusItem
  private let actions: Actions
  private let revealOnClick: () -> Bool
  private let revealState: () -> RevealState

  init(actions: Actions, revealOnClick: @escaping () -> Bool, revealState: @escaping () -> RevealState) {
    self.actions = actions
    self.revealOnClick = revealOnClick
    self.revealState = revealState
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    super.init()
    statusItem.autosaveName = "\(BaretoItems.bundleID).\(BaretoItems.appIcon.key)"
    statusItem.behavior = []
    if let button = statusItem.button {
      button.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "Bareto")
      button.image?.isTemplate = true
      button.toolTip = "Bareto"
      button.setAccessibilityIdentifier(BaretoItems.appIcon.key)
      button.target = self
      button.action = #selector(clicked)
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
  }

  var frameOnScreen: CGRect? { statusItem.button?.window?.frame }

  @objc private func clicked() {
    let event = NSApp.currentEvent
    let wantsMenu =
      event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true || !revealOnClick()
    if wantsMenu {
      showMenu()
    } else {
      actions.toggleHidden()
    }
  }

  private func showMenu() {
    // A status item with a permanent menu never calls its action, so the menu is attached
    // only for the duration of this click.
    let menu = makeMenu()
    menu.delegate = self
    statusItem.menu = menu
    statusItem.button?.performClick(nil)
  }

  func menuDidClose(_ menu: NSMenu) { statusItem.menu = nil }

  private func makeMenu() -> NSMenu {
    let state = revealState()
    let menu = NSMenu()
    menu.addItem(
      item(state.hiddenShown ? "Hide Hidden Items" : "Show Hidden Items", #selector(toggleHidden))
    )
    menu.addItem(
      item(
        state.alwaysHiddenShown ? "Hide Always-Hidden Items" : "Show Always-Hidden Items",
        #selector(toggleAlwaysHidden)
      )
    )
    menu.addItem(.separator())
    menu.addItem(item("Settings…", #selector(openSettings), key: ","))
    if actions.checkForUpdates != nil {
      menu.addItem(item("Check for Updates…", #selector(checkForUpdates)))
    }
    menu.addItem(.separator())
    menu.addItem(item("Quit Bareto", #selector(quit), key: "q"))
    return menu
  }

  private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
    item.target = self
    return item
  }

  @objc private func toggleHidden() { actions.toggleHidden() }

  @objc private func toggleAlwaysHidden() { actions.toggleAlwaysHidden() }

  @objc private func openSettings() { actions.openSettings() }

  @objc private func checkForUpdates() { actions.checkForUpdates?() }

  @objc private func quit() { actions.quit() }
}
