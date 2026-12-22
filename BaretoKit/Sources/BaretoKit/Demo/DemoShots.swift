import AppKit
import SwiftUI

/// `Bareto --demo-shots <folder>` renders the Shelf, the Secondary Bar and Settings with made-up
/// items and an in-memory config, captures each one over a plain backdrop into `<folder>` as PNG,
/// and quits. It reads nothing from the real menu bar and never writes the real config, so the
/// pictures are safe to publish. Capturing needs the Screen Recording permission.
@MainActor
final class DemoShots: NSObject, NSApplicationDelegate {
  private let output: URL
  private var keepAlive: [NSWindow] = []

  init(output: URL) {
    self.output = output
  }

  private struct DemoApp {
    let name: String
    let symbol: String
    let color: NSColor
  }

  private static let apps: [DemoApp] = [
    DemoApp(name: "Cloud Sync", symbol: "icloud.fill", color: .systemBlue),
    DemoApp(name: "Backup", symbol: "externaldrive.fill", color: .systemGray),
    DemoApp(name: "VPN", symbol: "lock.shield.fill", color: .systemGreen),
    DemoApp(name: "Calendar", symbol: "calendar", color: .systemRed),
    DemoApp(name: "Notes", symbol: "note.text", color: .systemYellow),
    DemoApp(name: "Timer", symbol: "timer", color: .systemOrange),
    DemoApp(name: "Music", symbol: "music.note", color: .systemPink),
    DemoApp(name: "Screenshots", symbol: "camera.viewfinder", color: .systemPurple),
    DemoApp(name: "Weather", symbol: "cloud.sun.fill", color: .systemTeal),
    DemoApp(name: "Clipboard", symbol: "doc.on.clipboard.fill", color: .systemIndigo),
    DemoApp(name: "Translate", symbol: "character.bubble.fill", color: .systemCyan),
    DemoApp(name: "Monitor", symbol: "gauge.with.dots.needle.67percent", color: .systemBrown),
  ]

  private static func id(_ name: String) -> MenuItemID {
    MenuItemID(bundleID: "com.example.\(name.lowercased().replacingOccurrences(of: " ", with: ""))", key: "item")
  }

  // MARK: - Demo data

  private func makeItems() -> [MenuBarItem] {
    Self.apps.enumerated().map { index, app in
      MenuBarItem(
        id: Self.id(app.name), title: app.name, ownerName: app.name, pid: Int32(90_000 + index),
        frame: CGRect(x: 600 + CGFloat(index) * 30, y: 0, width: 26, height: 24))
    }
  }

  private func makeConfig() -> AppConfig {
    var config = AppConfig()
    config.shelf.groups = [
      ShelfGroup(name: "Work", members: ["VPN", "Calendar", "Notes", "Timer"].map(Self.id)),
      ShelfGroup(name: "Media", members: ["Music", "Screenshots"].map(Self.id)),
      ShelfGroup(name: "Cloud", members: ["Cloud Sync", "Backup"].map(Self.id)),
    ]
    config.curtain.enabled = true
    config.curtain.hidden = ["Backup", "Clipboard", "Translate"].map(Self.id)
    config.curtain.alwaysHiddenItems = [Self.id("VPN")]
    config.activeProfile.menuBarStyle = BarStyle(kind: .gradient, cornerRadius: 8, inset: true)
    return config
  }

  private static func appIcon(_ app: DemoApp) -> NSImage {
    let size = NSSize(width: 128, height: 128)
    return NSImage(size: size, flipped: false) { rect in
      let tile = rect.insetBy(dx: 10, dy: 10)
      let path = NSBezierPath(roundedRect: tile, xRadius: 24, yRadius: 24)
      NSGradient(starting: app.color.blended(withFraction: 0.25, of: .white)!, ending: app.color)?
        .draw(in: path, angle: -90)
      let config = NSImage.SymbolConfiguration(pointSize: 54, weight: .semibold)
        .applying(.init(paletteColors: [.white]))
      if let symbol = NSImage(systemSymbolName: app.symbol, accessibilityDescription: app.name)?
        .withSymbolConfiguration(config)
      {
        let s = symbol.size
        symbol.draw(
          in: NSRect(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2, width: s.width, height: s.height))
      }
      return true
    }
  }

  private static func glyph(_ app: DemoApp) -> NSImage {
    let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
      .applying(.init(paletteColors: [.labelColor]))
    return NSImage(systemSymbolName: app.symbol, accessibilityDescription: app.name)?
      .withSymbolConfiguration(config) ?? NSImage()
  }

  // MARK: - Run

  func applicationDidFinishLaunching(_ notification: Notification) {
    try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let items = makeItems()
    for (index, app) in Self.apps.enumerated() { ItemIcons.demo[Int32(90_000 + index)] = Self.appIcon(app) }
    let glyphs = Dictionary(uniqueKeysWithValues: Self.apps.enumerated().map { (Int32(90_000 + $0), Self.glyph($1)) })

    let environment = AppEnvironment(
      configStore: InMemoryConfigStore(makeConfig()),
      permissions: FakePermissions(granted: Set(Permission.allCases)),
      loginItem: FakeLoginItem()
    )
    let model = AppModel(environment: environment)
    let store = MenuBarItemStore(
      accessibility: environment.accessibility, apps: environment.runningApps, source: .agent)
    store.showDemoItems(items)
    let images = ItemImageProvider(capture: FakeScreenRegionCapture(), appIcon: { glyphs[$0] })
    let shelfModel = ShelfModel(store: store, settings: { [model] in model.config.shelf })
    shelfModel.reload()
    let barModel = SecondaryBarModel(store: store, groups: { [model] in model.config.shelf.groups }, open: { _ in })
    barModel.reload()
    let automation = AutomationCoordinator(model: model, facts: FactsMonitor(sources: [:]))
    let navigation = SettingsNavigation()

    func settings() -> some View {
      SettingsView()
        .environmentObject(model)
        .environmentObject(store)
        .environmentObject(images)
        .environmentObject(HotkeyCenter())
        .environmentObject(automation)
        .environmentObject(UpdateController(info: [:]))
        .environmentObject(
          LicenseModel(verifier: LicenseVerifier(publicKeyBase64: nil), store: InMemoryLicenseStore())
        )
        .environmentObject(navigation)
    }

    NSApp.setActivationPolicy(.accessory)
    let backdrop = makeBackdrop()
    keepAlive.append(backdrop)

    Task {
      await shoot("shelf", panel(ShelfView().environmentObject(shelfModel).environmentObject(images)))
      await shoot("secondary-bar", panel(SecondaryBarView().environmentObject(barModel).environmentObject(images)))
      for (name, pane) in [
        ("settings-general", SettingsPane.general), ("settings-items", .shelf), ("settings-hidden", .hidden),
        ("settings-appearance", .appearance),
      ] {
        navigation.selection = pane
        await shoot(name, window(settings()))
      }
      NSApp.terminate(nil)
    }
  }

  // MARK: - Windows

  private var screen: NSScreen { NSScreen.main ?? NSScreen.screens[0] }

  /// Covers the screen below the menu bar, so nothing of the user's own shows in or behind a shot.
  private func makeBackdrop() -> NSWindow {
    let frame = screen.visibleFrame
    let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.level = .floating
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(
      rootView: LinearGradient(
        colors: [Color(red: 0.13, green: 0.47, blue: 0.55), Color(red: 0.24, green: 0.25, blue: 0.55)],
        startPoint: .topLeading, endPoint: .bottomTrailing))
    window.orderFrontRegardless()
    return window
  }

  private func panel(_ view: some View) -> NSWindow {
    let hosting = NSHostingView(rootView: view)
    let size = hosting.fittingSize
    let window = NSPanel(
      contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = true
    window.contentView = hosting
    return window
  }

  private func window(_ view: some View) -> NSWindow {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 860, height: 580),
      styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.title = "Bareto Settings"
    window.contentView = NSHostingView(rootView: view)
    return window
  }

  /// Shows `window` centred over the backdrop, captures it with a margin of backdrop around it,
  /// and closes it.
  private func shoot(_ name: String, _ window: NSWindow) async {
    window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
    window.isReleasedWhenClosed = false
    let visible = screen.visibleFrame
    window.setFrameOrigin(
      NSPoint(x: visible.midX - window.frame.width / 2, y: visible.midY - window.frame.height / 2))
    window.orderFrontRegardless()
    try? await Task.sleep(for: .milliseconds(900))
    let margin: CGFloat = 48
    let rect = BarScreens.flip(window.frame.insetBy(dx: -margin, dy: -margin))
    if let image = await SystemScreenRegionCapture().capture(rect) {
      let rep = NSBitmapImageRep(cgImage: image)
      try? rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent("\(name).png"))
      print("wrote \(name).png")
    } else {
      print("could not capture \(name): Screen Recording permission missing?")
    }
    window.orderOut(nil)
  }
}
