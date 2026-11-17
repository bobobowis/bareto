import AppKit

/// Bareto's own icon in the menu bar.
@MainActor
final class AppStatusItemController: NSObject {
  private let statusItem: NSStatusItem
  private let onOpenSettings: () -> Void
  private let onQuit: () -> Void

  init(onOpenSettings: @escaping () -> Void, onQuit: @escaping () -> Void) {
    self.onOpenSettings = onOpenSettings
    self.onQuit = onQuit
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    super.init()
    statusItem.autosaveName = "dev.bareto.Bareto.icon"
    statusItem.behavior = []
    if let button = statusItem.button {
      button.image = NSImage(
        systemSymbolName: "rectangle.topthird.inset.filled",
        accessibilityDescription: "Bareto"
      )
      button.image?.isTemplate = true
      button.toolTip = "Bareto"
    }
    statusItem.menu = makeMenu()
  }

  var frameOnScreen: CGRect? { statusItem.button?.window?.frame }

  private func makeMenu() -> NSMenu {
    let menu = NSMenu()
    let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
    settings.target = self
    menu.addItem(settings)
    menu.addItem(.separator())
    let quit = NSMenuItem(title: "Quit Bareto", action: #selector(quit), keyEquivalent: "q")
    quit.target = self
    menu.addItem(quit)
    return menu
  }

  @objc private func openSettings() { onOpenSettings() }

  @objc private func quit() { onQuit() }
}
