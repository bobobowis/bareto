import AppKit
import Combine
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, CommandPerforming {
  private var model: AppModel!
  private var store: MenuBarItemStore!
  private var shelfModel: ShelfModel!
  private var shelfOpener: ShelfItemOpener!
  private var shelf: ShelfController!
  private var activator: ItemActivator!
  private var images: ItemImageProvider!
  private var secondaryBarModel: SecondaryBarModel!
  private var secondaryBar: SecondaryBarController!
  private var pointerHover: PointerHoverController!
  private let overlay = MenuBarOverlayController()
  private let ownItems = OwnItemsController()
  private var curtain: CurtainController!
  private var groupStripModel: SecondaryBarModel!
  private var groupStrip: SecondaryBarController!
  private var groupAnchorX: CGFloat?
  private var widgets: WidgetController!
  private let updates = UpdateController()
  private let license = LicenseModel(
    verifier: LicenseVerifier(publicKeyBase64: Bundle.main.infoDictionary?["BaretoLicensePublicKey"] as? String),
    store: DefaultsLicenseStore()
  )
  private var clipboard: ClipboardHistory!
  private let focusSource = FocusFactSource()
  private var factsMonitor: FactsMonitor!
  private var automation: AutomationCoordinator!
  private var commandBarModel: CommandBarModel!
  private var commandBar: CommandBarController!
  private let hotkeys = HotkeyCenter()
  private var statusItem: AppStatusItemController!
  private var settingsWindow: SettingsWindowController!
  private var onboardingWindow: OnboardingWindowController!
  private var subscriptions: Set<AnyCancellable> = []

  public func applicationDidFinishLaunching(_ notification: Notification) {
    let environment = AppEnvironment.live()
    model = AppModel(environment: environment)
    let source = BarSource.forSystem(majorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
    store = MenuBarItemStore(accessibility: environment.accessibility, apps: environment.runningApps, source: source)

    statusItem = AppStatusItemController(
      actions: .init(
        click: { [weak self] in self?.iconClicked() ?? false },
        toggleShelf: { [weak self] in self?.shelf.toggle() },
        toggleSecondaryBar: { [weak self] in self?.secondaryBar.toggle() },
        openSettings: { [weak self] in self?.settingsWindow.show() },
        checkForUpdates: updates.isAvailable ? { [updates] in updates.checkForUpdates() } : nil,
        quit: { NSApp.terminate(nil) }
      )
    )
    activator = ItemActivator(store: store, accessibility: environment.accessibility)
    images = ItemImageProvider(capture: SystemScreenRegionCapture())
    shelfModel = ShelfModel(store: store, settings: { [model] in model!.config.shelf })
    shelfOpener = ShelfItemOpener(store: store, accessibility: environment.accessibility) { [activator] id in
      activator!.activate(id)
    }
    let refreshItems: () async -> Void = { [store, images] in
      store!.refresh()
      await images!.refresh(store!.items)
    }
    let iconAnchorX: (BarScreen) -> CGFloat? = { [store] screen in
      store!.frame(of: BaretoItems.appIcon, on: screen)?.maxX
    }
    shelf = ShelfController(model: shelfModel, images: images, iconAnchorX: iconAnchorX, refreshItems: refreshItems)
    shelfModel.onOpen = { [weak self] item in
      self?.shelf.hide()
      self?.shelfOpener.open(item)
    }
    shelfModel.onEdit = { [weak self] in
      self?.shelf.hide()
      self?.settingsWindow.show(pane: .shelf)
    }
    // Both strips open an item the way the Shelf does, so an item macOS has no room for in
    // the menu bar opens all the same.
    let open: (MenuBarItem) -> Void = { [weak self] item in self?.shelfOpener.open(item) }
    secondaryBarModel = SecondaryBarModel(store: store, groups: { [model] in model!.config.shelf.groups }, open: open)
    secondaryBarModel.style = { [weak self] in self?.profileInForce.secondaryBarStyle ?? BarStyle() }
    secondaryBar = SecondaryBarController(
      model: secondaryBarModel,
      images: images,
      placement: { [model] in model!.config.secondaryBar.placement },
      iconAnchorX: iconAnchorX,
      refreshItems: refreshItems
    )
    groupStripModel = SecondaryBarModel(store: store, groups: { [] }, open: open)
    groupStripModel.style = { [weak self] in self?.profileInForce.secondaryBarStyle ?? BarStyle() }
    groupStrip = SecondaryBarController(
      model: groupStripModel,
      images: images,
      placement: { .underIcon },
      iconAnchorX: { [weak self] _ in self?.groupAnchorX },
      refreshItems: refreshItems
    )
    curtain = CurtainController(store: store, capture: SystemBarBackdropCapture())
    ownItems.onGroupClicked = { [weak self] group in self?.showGroup(group) }
    pointerHover = PointerHoverController { [weak self] in
      guard let self, !self.secondaryBar.isVisible else { return }
      self.secondaryBar.show()
    }

    clipboard = ClipboardHistory(pasteboard: SystemPasteboard(), limit: model.config.commandBar.clipboardLimit)
    commandBarModel = CommandBarModel(
      store: store,
      accessibility: environment.accessibility,
      clipboard: clipboard,
      profiles: { [model] in model!.config.profiles },
      clipboardEnabled: { [model] in model!.config.commandBar.clipboardHistoryEnabled },
      handlers: .init(
        activateItem: { [activator] id in activator!.activate(id) },
        switchProfile: { [weak self] id in self?.switchProfile(id) },
        perform: { [weak self] action in self?.perform(action) },
        paste: { KeyEvents.pasteIntoFrontmostApp() },
        dismiss: {}
      )
    )
    commandBar = CommandBarController(model: commandBarModel)

    factsMonitor = FactsMonitor.live(focus: focusSource)
    automation = AutomationCoordinator(model: model, facts: factsMonitor)

    widgets = WidgetController(sampler: SystemWidgetSampler(focus: focusSource))

    CommandCenter.performer = self
    CrashReports.shared.start()
    registerHotkeys()
    makeWindows()
    observe()

    automation.start()
    store.startObserving()
    store.scheduleRefresh(after: .seconds(1))
    isReady = true
    let waiting = pendingURLs
    pendingURLs = []
    for url in waiting { handle(url) }

    if !model.config.hasCompletedOnboarding || !model.hasRequiredPermissions {
      onboardingWindow.show()
    }
    Log.app.info("Bareto launched, reading the bar from \(source.rawValue, privacy: .public)")
  }

  private func registerHotkeys() {
    hotkeys.register(.toggleShelf) { [weak self] in self?.shelf.toggle() }
    hotkeys.register(.toggleSecondaryBar) { [weak self] in self?.toggleSecondaryBar() }
    hotkeys.register(.toggleHidden) { [weak self] in self?.curtain.toggle() }
    hotkeys.register(.toggleCommandBar) { [weak self] in self?.showCommandBar() }
    hotkeys.onItemHotkey = { [weak self] id in
      self?.activator.activate(id)
    }
    hotkeys.registerSavedItemHotkeys()
    hotkeys.onProfileHotkey = { [weak self] id in self?.switchProfile(id) }
    model.config.profiles.forEach { hotkeys.registerProfile($0.id) }
  }

  private func makeWindows() {
    settingsWindow = SettingsWindowController {
      [model, store, images, clipboard, hotkeys, automation, updates, license] view in
      AnyView(
        view
          .environmentObject(model!)
          .environmentObject(store!)
          .environmentObject(images!)
          .environmentObject(clipboard!)
          .environmentObject(hotkeys)
          .environmentObject(automation!)
          .environmentObject(updates)
          .environmentObject(license)
      )
    }
    onboardingWindow = OnboardingWindowController(model: model)
  }

  private func observe() {
    model.$config
      .map(\.secondaryBar)
      .removeDuplicates()
      .sink { [weak self] settings in self?.pointerHover.update(settings) }
      .store(in: &subscriptions)
    model.$config
      .map(\.commandBar)
      .removeDuplicates()
      .sink { [weak self] settings in
        guard let clipboard = self?.clipboard else { return }
        clipboard.setLimit(settings.clipboardLimit)
        if settings.clipboardHistoryEnabled {
          clipboard.start()
        } else {
          clipboard.stop(clearing: true)
        }
      }
      .store(in: &subscriptions)
    // The profile a trigger or a display pairing calls for wins over the selected one.
    model.$config
      .combineLatest(automation.$effectiveProfileID)
      .map { config, id in (config.profiles.first { $0.id == id } ?? config.activeProfile).menuBarStyle }
      .removeDuplicates()
      .sink { [weak self] style in
        guard let self else { return }
        self.overlay.update(style: style, bars: self.store.bars)
        self.curtain.backdropChanged()
      }
      .store(in: &subscriptions)
    store.$bars
      .dropFirst()
      .sink { [weak self] bars in
        guard let self else { return }
        self.overlay.update(style: self.profileInForce.menuBarStyle, bars: bars)
        // The store publishes before it holds the new value; the cover reads it from the store.
        Task { @MainActor in self.curtain.barsChanged() }
      }
      .store(in: &subscriptions)
    model.$config
      .map(\.curtain)
      .removeDuplicates()
      .sink { [weak self] settings in self?.curtain.update(settings) }
      .store(in: &subscriptions)
    model.$config
      .map(\.spacers)
      .removeDuplicates()
      .sink { [weak self] spacers in self?.ownItems.sync(spacers: spacers) }
      .store(in: &subscriptions)
    model.$config
      .map(\.widgets)
      .removeDuplicates()
      .sink { [weak self] widgets in self?.widgets.sync(widgets) }
      .store(in: &subscriptions)
    model.$config
      .map(\.groups)
      .removeDuplicates()
      .sink { [weak self] groups in self?.ownItems.sync(groups: groups) }
      .store(in: &subscriptions)
    model.$grantedPermissions
      .removeDuplicates()
      .sink { [weak self] _ in self?.store.scheduleRefresh() }
      .store(in: &subscriptions)
    NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
      .sink { [weak self] _ in
        self?.overlay.screensChanged()
        self?.curtain.screensChanged()
      }
      .store(in: &subscriptions)
  }

  private var profileInForce: Profile {
    model.config.profiles.first { $0.id == automation.effectiveProfileID } ?? model.config.activeProfile
  }

  /// A plain click on the icon. False when Settings has it open nothing, so the menu shows.
  private func iconClicked() -> Bool {
    let settings = model.config.secondaryBar
    if model.config.shelf.openOnIconClick {
      shelf.toggle()
    } else if settings.enabled, settings.showOnIconClick {
      secondaryBar.toggle()
    } else {
      return false
    }
    return true
  }

  private func showGroup(_ group: ItemGroup) {
    store.refresh()
    let key = "group.\(group.id.uuidString)"
    let pointer = BarScreens.pointerLocation
    let screen = NotchGeometry.screen(containing: pointer, in: BarScreens.current())
    let id = MenuItemID(bundleID: BaretoItems.bundleID, key: key)
    groupAnchorX = screen.flatMap { store.frame(of: id, on: $0)?.maxX } ?? pointer.x
    groupStripModel.restrictTo = group.members
    groupStrip.toggle()
  }

  private func showCommandBar() {
    store.refresh()
    commandBar.toggle()
  }

  private func switchProfile(_ id: UUID) {
    guard model.config.profiles.contains(where: { $0.id == id }) else { return }
    model.config.activeProfileID = id
    automation.scheduleEvaluation()
  }

  private func perform(_ action: CommandBarAction) {
    switch action {
    case .toggleShelf: shelf.toggle()
    case .toggleSecondaryBar: toggleSecondaryBar()
    case .openSettings: settingsWindow.show()
    }
  }

  private func toggleSecondaryBar() {
    guard model.config.secondaryBar.enabled else { return }
    secondaryBar.toggle()
  }

  // MARK: - Commands from links, AppleScript and Shortcuts

  public var profileNames: [String] { model.config.profiles.map(\.name) }

  public var itemNames: [String] {
    store.refresh()
    return store.items.filter { $0.baretoKind == nil }.map(\.title)
  }

  public func perform(_ command: BaretoCommand) async throws {
    switch command {
    case .openItem(let name):
      let item = try findItem(named: name)
      activator.activate(item.id)
    case .switchProfile(let name):
      guard let profile = model.config.profiles.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })
      else { throw CommandError.unknownProfile(name) }
      switchProfile(profile.id)
    case .toggleShelf: shelf.toggle()
    case .toggleSecondaryBar: toggleSecondaryBar()
    case .toggleHidden: curtain.toggle()
    case .showCommandBar: showCommandBar()
    case .setFocus(let on): focusSource.set(on)
    case .openSettings(let pane):
      settingsWindow.show(pane: pane.flatMap(SettingsPane.init(rawValue:)))
    }
  }

  private func findItem(named name: String) throws -> MenuBarItem {
    guard model.hasRequiredPermissions else {
      throw CommandError.notReady("Bareto needs the Accessibility permission to work with menu bar items.")
    }
    store.refresh()
    guard let item = ItemNameMatcher.find(name, in: store.items.filter({ $0.baretoKind == nil })) else {
      throw CommandError.unknownItem(name)
    }
    return item
  }

  public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    settingsWindow.show()
    return false
  }

  /// A link can launch Bareto, and then arrives before launch has finished setting things up.
  private var isReady = false
  private var pendingURLs: [URL] = []

  public func application(_ application: NSApplication, open urls: [URL]) {
    guard isReady else {
      pendingURLs.append(contentsOf: urls)
      return
    }
    for url in urls { handle(url) }
  }

  private func handle(_ url: URL) {
    guard url.scheme == CommandURL.scheme else { return }
    if let command = CommandURL.parse(url) {
      Task {
        do {
          try await perform(command)
        } catch {
          Log.app.error("Link failed: \(error.localizedDescription, privacy: .public)")
        }
      }
      return
    }
    // The remaining hosts are verification aids, not part of the public link scheme.
    let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    switch url.host {
    case "diagnose":
      store.refresh()
      Diagnostics.write(
        Diagnostics.snapshot(
          model: model,
          statusItemFrame: statusItem.frameOnScreen,
          menuBar: menuBarDiagnostics()
        )
      )
      if query.contains(where: { $0.name == "ax" }) {
        Diagnostics.writeAccessibilityDump(environment: model.environment)
      }
    case "snapshot":
      Diagnostics.writeWindowSnapshots()
    case "capture", "axpress", "search", "record", "backdrop", "curtain-test":
      #if DEBUG
        handleMeasurementLink(url, query: query)
      #else
        Log.app.error("Unhandled URL: \(url.absoluteString, privacy: .public)")
      #endif
    case "appearance":
      switch query.first(where: { $0.name == "mode" })?.value {
      case "light": NSApp.appearance = NSAppearance(named: .aqua)
      case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
      default: NSApp.appearance = nil
      }
    case "style":
      if let kind = query.first(where: { $0.name == "kind" })?.value.flatMap(BarStyleKind.init(rawValue:)) {
        model.config.activeProfile.menuBarStyle.kind = kind
      }
    default:
      Log.app.error("Unhandled URL: \(url.absoluteString, privacy: .public)")
    }
  }

  #if DEBUG
    /// Links used while working out how a macOS version treats the bar. They capture the
    /// screen and press items, so they exist in debug builds only.
    private func handleMeasurementLink(_ url: URL, query: [URLQueryItem]) {
      switch url.host {
      case "capture":
        let height = query.first(where: { $0.name == "h" })?.value.flatMap(Double.init) ?? 40
        Task { await Diagnostics.writeBarCaptures(height: height) }
      case "backdrop":
        Task {
          let capture = SystemBarBackdropCapture()
          let directory = Diagnostics.outputURL.deletingLastPathComponent().appendingPathComponent("snapshots")
          try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
          var lines: [String] = []
          for (index, screen) in BarScreens.current().enumerated() {
            lines.append("display \(index) \(screen.barRect)")
            lines += await capture.describeWindows(over: screen.barRect)
            if let image = await capture.backdrop(of: screen.barRect),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            {
              try? png.write(to: directory.appendingPathComponent("backdrop-\(index).png"), options: .atomic)
            }
          }
          try? lines.joined(separator: "\n").write(
            to: directory.appendingPathComponent("backdrop-windows.txt"), atomically: true, encoding: .utf8)
        }
      case "curtain-test":
        // bareto://curtain-test?marker=<bundle ID>&all=1 treats that app's item as the marker.
        if query.contains(where: { $0.name == "all" }) { curtain.toggleAll() }
        if let extra = query.first(where: { $0.name == "widen" })?.value.flatMap(Double.init) {
          statusItem.widen(by: extra)
          return
        }
        curtain.useStandInMarker(query.first(where: { $0.name == "marker" })?.value)
      case "axpress":
        let path = (query.first(where: { $0.name == "path" })?.value ?? "").split(separator: ".").compactMap { Int($0) }
        if let agent = model.environment.runningApps.apps().first(where: {
          $0.bundleID == MenuBarTreeParser.agentBundleID
        }) {
          let done = model.environment.accessibility.perform("AXPress", pid: agent.pid, root: .application, path: path)
          Log.app.notice("axpress \(path) -> \(done)")
        }
      case "record":
        // bareto://record?n=<frames>: captures the top strip of every display n times in a row.
        let count = query.first(where: { $0.name == "n" })?.value.flatMap(Int.init) ?? 20
        Task { await Diagnostics.writeBarSequence(frames: count) }
      case "search":
        // bareto://search?q=<text>&drill=1 writes what the Command Bar would list to search.json.
        store.refresh()
        commandBarModel.reset()
        commandBarModel.query = query.first(where: { $0.name == "q" })?.value ?? ""
        let drill = query.contains { $0.name == "drill" }
        Task {
          if drill { await commandBarModel.drillIntoSelected() }
          let lines = commandBarModel.results.map { "\($0.section.rawValue): \($0.title)" }
          let file = Diagnostics.outputURL.deletingLastPathComponent().appendingPathComponent("search.json")
          try? JSONEncoder().encode(lines).write(to: file, options: .atomic)
        }
      default: break
      }
    }
  #endif

  private func menuBarDiagnostics() -> DiagnosticsSnapshot.MenuBar {
    func describe(_ items: [MenuBarItem]) -> [DiagnosticsSnapshot.Item] {
      items.map {
        DiagnosticsSnapshot.Item(
          id: $0.id.description,
          title: $0.title,
          x: $0.frame.minX,
          width: $0.frame.width,
          onScreen: $0.isOnScreen
        )
      }
    }
    var diagnostics = DiagnosticsSnapshot.MenuBar(
      source: store.source.rawValue,
      barCount: store.bars.count,
      items: describe(store.items),
      shelfVisible: shelf.isVisible,
      shelfSections: shelfModel.sections.map { "\($0.title): " + $0.items.map(\.title).joined(separator: ", ") },
      secondaryBarVisible: secondaryBar.isVisible,
      secondaryBarFrame: secondaryBar.frame.map { [$0.minX, $0.minY, $0.width, $0.height] },
      secondaryBarItems: secondaryBarModel.items.map(\.id.description),
      commandBarVisible: commandBar.isVisible,
      commandBarResults: commandBarModel.results.count,
      clipboardRunning: clipboard.isRunning,
      clipboardEntries: clipboard.entries.count,
      activeTriggers: automation.activeTriggers.compactMap { id in
        model.config.triggers.first { $0.id == id }?.name
      },
      effectiveProfile: model.config.profiles.first { $0.id == automation.effectiveProfileID }?.name,
      facts: Diagnostics.describe(factsMonitor.current()),
      runningFactSources: factsMonitor.runningKinds.map { "\($0)" }.sorted(),
      styleKind: model.config.activeProfile.menuBarStyle.kind.rawValue,
      overlayWindows: overlay.windowCount,
      spacerItems: ownItems.counts.spacers,
      groupItems: ownItems.counts.groups,
      systemSpacing: SpacingController(defaults: SystemHostDefaults()).current?.rawValue ?? "custom",
      widgets: widgets.currentTexts,
      updatesConfigured: updates.isAvailable,
      license: license.state.summary,
      crashReports: CrashReports.count()
    )
    diagnostics.curtain = curtain.diagnostics
    diagnostics.bars = store.bars.map { bar in
      let items = ItemIdentity.identify(bar.items).map {
        "\($0.id.bundleID.split(separator: ".").last ?? "")/\($0.id.key)@\(Int($0.frame.minX))+\(Int($0.frame.width))\($0.isOnScreen ? "" : "!")"
      }
      return
        "read=\(Int(store.lastRefreshMilliseconds))ms w=\(Int(bar.frame.width)) overflow=\(bar.overflowIndicator != nil) | "
        + items.joined(separator: " ")
    }
    return diagnostics
  }
}
