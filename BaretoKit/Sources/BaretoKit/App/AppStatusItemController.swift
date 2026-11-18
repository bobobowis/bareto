import AppKit

/// Bareto's own icon in the menu bar. A plain click opens the Shelf or the Secondary Bar,
/// whichever Settings says; a right-click or Control-click opens the menu.
@MainActor
final class AppStatusItemController: NSObject, NSMenuDelegate {
  struct Actions {
    /// A plain click. Returns false when nothing is set to open, so the menu shows instead.
    var click: () -> Bool
    var toggleShelf: () -> Void
    var toggleSecondaryBar: () -> Void
    var openSettings: () -> Void
    var checkForUpdates: (() -> Void)?
    var quit: () -> Void
  }

  private let statusItem: NSStatusItem
  private let actions: Actions

  init(actions: Actions) {
    self.actions = actions
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    super.init()
    statusItem.autosaveName = "\(BaretoItems.bundleID).\(BaretoItems.appIcon.key)"
    statusItem.behavior = []
    if let button = statusItem.button {
      button.image = BaretoGlyph.image()
      button.toolTip = "Bareto"
      button.setAccessibilityIdentifier(BaretoItems.appIcon.key)
      button.target = self
      button.action = #selector(clicked)
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
  }

  var frameOnScreen: CGRect? { statusItem.button?.window?.frame }

  #if DEBUG
    /// Widens the icon by `extra` points, to see how Bareto follows items that shift.
    func widen(by extra: CGFloat) {
      statusItem.length = extra > 0 ? 36 + extra : NSStatusItem.variableLength
    }
  #endif

  @objc private func clicked() {
    let event = NSApp.currentEvent
    let wantsMenu = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
    if wantsMenu || !actions.click() { showMenu() }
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
    let menu = NSMenu()
    menu.addItem(item("Shelf", #selector(toggleShelf)))
    menu.addItem(item("Secondary Bar", #selector(toggleSecondaryBar)))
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

  @objc private func toggleShelf() { actions.toggleShelf() }

  @objc private func toggleSecondaryBar() { actions.toggleSecondaryBar() }

  @objc private func openSettings() { actions.openSettings() }

  @objc private func checkForUpdates() { actions.checkForUpdates?() }

  @objc private func quit() { actions.quit() }
}
