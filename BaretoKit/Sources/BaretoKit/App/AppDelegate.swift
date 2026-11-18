import AppKit
import Combine
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, CommandPerforming {
  private var model: AppModel!
  private var store: MenuBarItemStore!
  private var dividers: StatusItemDividers!
  private var shelfModel: ShelfModel!
  private var shelfOpener: ShelfItemOpener!
  private var shelf: ShelfController!
  private var reveal: RevealController!
  private var coordinator: LayoutCoordinator!
  private var activator: ItemActivator!
  private var images: ItemImageProvider!
  private var layoutEditor: LayoutEditorModel!
  private var notch: NotchController!
  private var secondaryBarModel: SecondaryBarModel!
  private var secondaryBar: SecondaryBarController!
  private var pointerReveal: PointerRevealController!
  private let overlay = MenuBarOverlayController()
  private let ownItems = OwnItemsController()
  private var groupStripModel: SecondaryBarModel!
  private var groupStrip: SecondaryBarController!
  private var groupAnchorX: CGFloat?
  private var widgets: WidgetController!
  private let updates = UpdateController()
  private let license = LicenseModel(
    verifier: LicenseVerifier(publicKeyBase64: Bundle.main.infoDictionary?["BaretoLicensePublicKey"] as? String),
    store: DefaultsLicenseStore()
  )
  private var updateDetector = UpdateDetector()
  private var updateRehide: Task<Void, Never>?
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
    let strategy = HidingStrategy.forSystem(
      majorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    )
    store = MenuBarItemStore(
      accessibility: environment.accessibility,
      apps: environment.runningApps,
      strategy: strategy
    )

    // The icon is created first so that it ends up right of both dividers, in the shown section.
    statusItem = AppStatusItemController(
      actions: .init(
        toggleHidden: { [weak self] in self?.iconClicked() },
        toggleAlwaysHidden: { [weak self] in self?.reveal.send(.toggleAlwaysHidden) },
        openSettings: { [weak self] in self?.settingsWindow.show() },
        checkForUpdates: updates.isAvailable ? { [updates] in updates.checkForUpdates() } : nil,
        quit: { NSApp.terminate(nil) }
      ),
      revealOnClick: { [weak self] in self?.model.config.general.revealOnClick ?? true },
      revealState: { [weak self] in self?.reveal.state ?? .collapsed }
    )
    dividers = StatusItemDividers(strategy: strategy)
    reveal = RevealController(
      dividers: dividers,
      timer: SystemRehideTimer(),
      settings: model.config.general,
      applyInitialState: false
    )

    let pointer = SystemPointerEvents()
    coordinator = LayoutCoordinator(store: store, mover: DragItemMover(pointer: pointer), reveal: reveal)
    activator = ItemActivator(
      store: store,
      accessibility: environment.accessibility,
      pointer: pointer,
      reveal: reveal
    )
    images = ItemImageProvider(capture: SystemScreenRegionCapture())
    reveal.prepareToHide = { [weak self] in self?.normalizationBeforeHiding() }
    store.ownKey = { [weak self] width in self?.dividers.key(forSlotWidth: width) }
    dividers.sectionsInUse = { [weak self] in
      guard let self, self.model.environment.permissions.isGranted(.accessibility) else { return (true, true) }
      return (!self.store.sections.hidden.isEmpty, !self.store.sections.alwaysHidden.isEmpty)
    }
    layoutEditor = LayoutEditorModel(model: model, store: store, coordinator: coordinator, images: images)
    notch = NotchController(model: model, store: store, coordinator: coordinator) { BarScreens.current() }
    secondaryBarModel = SecondaryBarModel(
      store: store,
      activator: activator,
      settings: { [model] in (model!.config.secondaryBar, model!.config.notch) },
      screen: { BarScreens.main() }
    )
    secondaryBar = SecondaryBarController(
      model: secondaryBarModel,
      images: images,
      placement: { [model] in model!.config.secondaryBar.placement },
      iconAnchorX: { [store] in store!.items.first { $0.baretoKind == .appIcon }?.frame.maxX },
      refreshItems: { [store, images] in
        store!.refresh()
        await images!.refresh(store!.items)
      }
    )
    secondaryBarModel.style = { [model] in model!.config.activeProfile.secondaryBarStyle }
    dividers.isEnabled = model.config.shelf.hidesItems
    shelfModel = ShelfModel(store: store, settings: { [model] in model!.config.shelf })
    shelfOpener = ShelfItemOpener(store: store, accessibility: environment.accessibility) { [activator] id in
      _ = await activator!.activate(id)
    }
    shelf = ShelfController(
      model: shelfModel,
      images: images,
      iconAnchorX: { [store] in store!.items.first { $0.baretoKind == .appIcon }?.frame.maxX },
      refreshItems: { [store, images] in
        store!.refresh()
        await images!.refresh(store!.items)
      }
    )
    shelfModel.onOpen = { [weak self] item in
      self?.shelf.hide()
      self?.shelfOpener.open(item)
    }
    shelfModel.onEdit = { [weak self] in
      self?.shelf.hide()
      self?.settingsWindow.show(pane: .shelf)
    }
    groupStripModel = SecondaryBarModel(
      store: store,
      activator: activator,
      settings: { [model] in (model!.config.secondaryBar, model!.config.notch) },
      screen: { BarScreens.main() }
    )
    groupStripModel.style = { [model] in model!.config.activeProfile.secondaryBarStyle }
    groupStrip = SecondaryBarController(
      model: groupStripModel,
      images: images,
      placement: { .underIcon },
      iconAnchorX: { [weak self] in self?.groupAnchorX },
      refreshItems: { [store, images] in
        store!.refresh()
        await images!.refresh(store!.items)
      }
    )
    ownItems.onGroupClicked = { [weak self] group in self?.showGroup(group) }
    pointerReveal = PointerRevealController(
      onReveal: { [weak self] in self?.hoverRevealed() },
      onInteraction: { [weak self] began in self?.reveal.send(began ? .interactionBegan : .interactionEnded) },
      onPressOutsideBar: { [weak self] in self?.activator.endHold() }
    )

    clipboard = ClipboardHistory(pasteboard: SystemPasteboard(), limit: model.config.commandBar.clipboardLimit)
    commandBarModel = CommandBarModel(
      store: store,
      accessibility: environment.accessibility,
      clipboard: clipboard,
      profiles: { [model] in model!.config.profiles },
      clipboardEnabled: { [model] in model!.config.commandBar.clipboardHistoryEnabled },
      handlers: .init(
        activateItem: { [activator] id in _ = await activator!.activate(id) },
        switchProfile: { [weak self] id in self?.switchProfile(id) },
        perform: { [weak self] action in self?.perform(action) },
        paste: { KeyEvents.pasteIntoFrontmostApp() },
        dismiss: {}
      )
    )
    commandBar = CommandBarController(model: commandBarModel)

    factsMonitor = FactsMonitor.live(focus: focusSource)
    automation = AutomationCoordinator(model: model, facts: factsMonitor) { [weak self] layout in
      await self?.applyAutomatedLayout(layout)
    }

    widgets = WidgetController(sampler: SystemWidgetSampler(focus: focusSource))

    CommandCenter.performer = self
    CrashReports.shared.start()
    registerHotkeys()
    makeWindows()
    observe()

    automation.start()
    store.startObserving()
    hideAfterLaunch()
    store.scheduleRefresh(after: .seconds(1))
    isReady = true
    let waiting = pendingURLs
    pendingURLs = []
    for url in waiting { handle(url) }

    if !model.config.hasCompletedOnboarding || !model.hasRequiredPermissions {
      onboardingWindow.show()
    }
    Log.app.info("Bareto launched, hiding strategy \(strategy.rawValue, privacy: .public)")
  }

  private func registerHotkeys() {
    hotkeys.register(.toggleHidden) { [weak self] in self?.reveal.send(.toggleHidden) }
    hotkeys.register(.toggleAlwaysHidden) { [weak self] in self?.reveal.send(.toggleAlwaysHidden) }
    hotkeys.register(.toggleSecondaryBar) { [weak self] in self?.toggleSecondaryBar() }
    hotkeys.register(.toggleCommandBar) { [weak self] in self?.showCommandBar() }
    hotkeys.onItemHotkey = { [weak self] id in
      Task { _ = await self?.activator.activate(id) }
    }
    hotkeys.registerSavedItemHotkeys()
    hotkeys.onProfileHotkey = { [weak self] id in self?.switchProfile(id) }
    model.config.profiles.forEach { hotkeys.registerProfile($0.id) }
    hotkeys.register(.swapSections) { [weak self] in
      Task { await self?.notch.swapShownAndHidden() }
    }
  }

  private func makeWindows() {
    settingsWindow = SettingsWindowController {
      [model, store, reveal, layoutEditor, images, notch, clipboard, hotkeys, automation, updates, license] view in
      AnyView(
        view
          .environmentObject(model!)
          .environmentObject(store!)
          .environmentObject(reveal!)
          .environmentObject(layoutEditor!)
          .environmentObject(images!)
          .environmentObject(notch!)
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
    reveal.onStateChange = { [weak self] state in
      self?.store.revealStateChanged(to: state)
      self?.store.scheduleRefresh(after: .milliseconds(800))
      self?.updatePointerMonitoring()
      if state.hiddenShown { self?.capturePicturesWhileOnView() }
    }
    model.$config
      .map(\.general)
      .removeDuplicates()
      .sink { [weak self] general in
        self?.reveal.update(settings: general)
        self?.updatePointerMonitoring(general: general)
      }
      .store(in: &subscriptions)
    model.$config
      .map(\.shelf.hidesItems)
      .removeDuplicates()
      // Not in the middle of the change itself: adding and removing status items makes the
      // system lay the bar out again, and the settings window is still being drawn.
      .receive(on: DispatchQueue.main)
      .sink { [weak self] hides in
        self?.dividers.isEnabled = hides
        self?.store.scheduleRefresh(after: .seconds(1))
      }
      .store(in: &subscriptions)
    model.$config
      .map(\.secondaryBar)
      .removeDuplicates()
      .sink { [weak self] secondaryBar in self?.updatePointerMonitoring(secondaryBar: secondaryBar) }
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
    model.$config
      .map { $0.activeProfile.menuBarStyle }
      .removeDuplicates()
      .sink { [weak self] style in
        guard let self else { return }
        self.overlay.update(style: style, bars: self.store.bars)
      }
      .store(in: &subscriptions)
    store.$bars
      .dropFirst()
      .sink { [weak self] bars in
        guard let self else { return }
        self.overlay.update(style: self.model.config.activeProfile.menuBarStyle, bars: bars)
      }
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
    store.$sections
      .dropFirst()
      .sink { [weak self] _ in
        // Runs after the store has published, so the controllers read the new sections.
        Task { @MainActor in
          await self?.notch.itemsChanged()
          self?.showChangedItems()
        }
      }
      .store(in: &subscriptions)
    NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
      .sink { [weak self] _ in
        self?.dividers.displaysChanged()
        self?.overlay.screensChanged()
      }
      .store(in: &subscriptions)
  }

  private func updatePointerMonitoring(general: GeneralSettings? = nil, secondaryBar: SecondaryBarSettings? = nil) {
    pointerReveal.update(
      general: general ?? model.config.general,
      secondaryBar: secondaryBar ?? model.config.secondaryBar,
      revealState: reveal.state
    )
  }

  private func iconClicked() {
    let settings = model.config.secondaryBar
    if model.config.shelf.openOnIconClick {
      shelf.toggle()
    } else if settings.enabled, settings.showOnIconClick {
      secondaryBar.toggle()
    } else {
      reveal.send(.toggleHidden)
    }
  }

  private func hoverRevealed() {
    let settings = model.config.secondaryBar
    if settings.enabled, settings.showOnHover {
      if !secondaryBar.isVisible { secondaryBar.show() }
    } else {
      reveal.send(.showHidden)
    }
  }

  /// "Show briefly when this item changes": reveals the hidden section for the item's set time.
  private func showChangedItems() {
    let watched = Set(model.config.itemOptions.filter(\.showOnUpdate).map(\.id))
    let changed = updateDetector.changedItems(in: store.items, watching: watched)
    let hiddenIDs = Set((store.sections.hidden + store.sections.alwaysHidden).map(\.id))
    let relevant = changed.filter { hiddenIDs.contains($0.id) }
    guard !relevant.isEmpty, !reveal.state.hiddenShown else { return }
    let duration = relevant.map { model.config.options(for: $0.id).showOnUpdateDuration }.max() ?? 5
    reveal.send(.showHidden)
    updateRehide?.cancel()
    updateRehide = Task { [weak self] in
      try? await Task.sleep(for: .seconds(duration))
      guard !Task.isCancelled else { return }
      self?.reveal.send(.rehideTimerFired)
    }
  }

  private func showGroup(_ group: ItemGroup) {
    store.refresh()
    let key = "group.\(group.id.uuidString)"
    groupAnchorX = store.items.first { $0.id.key == key }?.frame.maxX ?? BarScreens.pointerLocation.x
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
    automation.invalidate()
    automation.scheduleEvaluation()
  }

  /// Applies a layout that profiles or triggers asked for. Unlike a manual edit it is not saved
  /// back into the profile: a trigger's temporary change must not become the profile.
  private func applyAutomatedLayout(_ layout: BarLayout) async {
    guard model.hasRequiredPermissions, model.config.shelf.hidesItems else { return }
    store.refresh()
    guard layout != BarLayout(store.sections) else { return }
    let result = await coordinator.apply(layout, newItemPlacement: model.config.general.newItemPlacement)
    if !result.failed.isEmpty {
      Log.automation.error("Automation could not move \(result.failed.count) item(s)")
    }
    store.refresh()
  }

  private func perform(_ action: CommandBarAction) {
    switch action {
    case .toggleHidden: reveal.send(.toggleHidden)
    case .toggleAlwaysHidden: reveal.send(.toggleAlwaysHidden)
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
    case .showItem(let name): try await moveItem(named: name) { _ in .shown }
    case .hideItem(let name): try await moveItem(named: name) { _ in .hidden }
    case .toggleItem(let name): try await moveItem(named: name) { $0 == .shown ? .hidden : .shown }
    case .openItem(let name):
      let item = try findItem(named: name)
      _ = await activator.activate(item.id)
    case .switchProfile(let name):
      guard let profile = model.config.profiles.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })
      else { throw CommandError.unknownProfile(name) }
      switchProfile(profile.id)
    case .revealHidden: reveal.send(.showHidden)
    case .revealAll:
      if !reveal.state.alwaysHiddenShown { reveal.send(.toggleAlwaysHidden) }
    case .hideHidden: reveal.send(.hideAll)
    case .toggleHidden: reveal.send(.toggleHidden)
    case .toggleSecondaryBar: toggleSecondaryBar()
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

  private func moveItem(named name: String, to target: (MenuBarSection) -> MenuBarSection) async throws {
    let item = try findItem(named: name)
    let current = store.sections.section(of: item.id) ?? .shown
    let wanted = target(current)
    guard wanted != current else { return }
    await layoutEditor.move(item.id, to: wanted)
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
      notch.refresh()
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
    case "shelf":
      shelf.toggle()
    case "snapshot":
      Diagnostics.writeWindowSnapshots()
    case "capture", "divider", "move", "arrange", "axpress", "search", "tune", "record":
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
    /// Links used while working out how a macOS version treats the bar. They move items and
    /// capture the screen, so they exist in debug builds only.
    private func handleMeasurementLink(_ url: URL, query: [URLQueryItem]) {
      switch url.host {
      case "capture":
        let height = query.first(where: { $0.name == "h" })?.value.flatMap(Double.init) ?? 40
        Task { await Diagnostics.writeBarCaptures(height: height) }
      case "divider":
        func length(_ name: String) -> CGFloat? {
          query.first(where: { $0.name == name })?.value.flatMap(Double.init).map { CGFloat($0) }
        }
        if let visible = query.first(where: { $0.name == "visible" })?.value {
          dividers.setFillersVisibleForVerification(visible == "1")
        }
        dividers.setLengthsForVerification(
          hidden: length("hidden"),
          alwaysHidden: length("always"),
          fillers: length("fillers")
        )
      case "move":
        // bareto://move?item=<part of id>&left=<part of id> (or right=), optional ms= per event
        func value(_ name: String) -> String? { query.first(where: { $0.name == name })?.value }
        func find(_ part: String?) -> MenuBarItem? {
          guard let part else { return nil }
          return store.items.first { $0.id.description.contains(part) }
        }
        store.refresh()
        let anchorLeft = find(value("left"))
        let anchorRight = find(value("right"))
        if let item = find(value("item")), let anchor = anchorLeft ?? anchorRight {
          let destination: MoveDestination = anchorLeft != nil ? .leftOf(anchor.id) : .rightOf(anchor.id)
          let interval = Duration.milliseconds(value("ms").flatMap(Int.init) ?? 12)
          let mover = DragItemMover(pointer: SystemPointerEvents(), eventInterval: interval)
          Task {
            let done = await mover.perform(ItemMove(item: item.id, destination: destination), items: store.items)
            Log.app.notice("move \(item.id.description) -> \(done)")
          }
        }
      case "arrange":
        reveal.setArranging(query.first(where: { $0.name == "on" })?.value == "1")
      case "axpress":
        let path = (query.first(where: { $0.name == "path" })?.value ?? "").split(separator: ".").compactMap { Int($0) }
        if let agent = model.environment.runningApps.apps().first(where: {
          $0.bundleID == MenuBarTreeParser.agentBundleID
        }) {
          let done = model.environment.accessibility.perform("AXPress", pid: agent.pid, root: .application, path: path)
          Log.app.notice("axpress \(path) -> \(done)")
        }
      case "tune":
        // bareto://tune?step=<points>&ms=<pause>: how fast the divider groups widen.
        if let step = query.first(where: { $0.name == "step" })?.value.flatMap(Double.init) {
          dividers.growthStep = CGFloat(step)
        }
        if let pause = query.first(where: { $0.name == "ms" })?.value.flatMap(Int.init) {
          dividers.stepMilliseconds = pause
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

  private var pictureTask: Task<Void, Never>?

  /// Hidden items can only be pictured while they are in the bar, so each reveal is used to take
  /// their pictures; the Secondary Bar and Command Bar then show those instead of app icons.
  private func capturePicturesWhileOnView() {
    guard model.environment.permissions.isGranted(.screenRecording) else { return }
    pictureTask?.cancel()
    pictureTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(1))
      guard !Task.isCancelled, let self, self.reveal.state.hiddenShown else { return }
      self.store.refresh()
      await self.images.refresh(self.store.items)
    }
  }

  private var normalizedSignature: [MenuItemID]?

  /// Hidden items are read while still on view, and put on the correct side of the dividers'
  /// fillers when the user has moved things by hand since the last time.
  private func normalizationBeforeHiding() -> (() async -> Void)? {
    guard model.config.shelf.hidesItems else { return nil }
    guard store.strategy == .overflow, model.environment.permissions.isGranted(.accessibility), !coordinator.isApplying
    else { return nil }
    store.refresh()
    let signature = store.hiddenSectionsSignature
    guard signature != normalizedSignature else { return nil }
    return { [weak self] in
      guard let self else { return }
      await self.coordinator.normalize()
      self.store.refresh()
      self.normalizedSignature = self.store.hiddenSectionsSignature
    }
  }

  /// First hide after launch: the status items need a moment to appear in the bar before the
  /// arrangement can be read.
  private func hideAfterLaunch() {
    Task {
      try? await Task.sleep(for: .milliseconds(600))
      let canArrange =
        model.config.shelf.hidesItems && store.strategy == .overflow
        && model.environment.permissions.isGranted(.accessibility)
      // Automation may be applying the profile's layout already; the two must not interleave.
      while coordinator.isApplying { try? await Task.sleep(for: .milliseconds(100)) }
      // The active profile's layout is the one record of what is hidden. The system puts a
      // relaunched app's markers back only roughly, so the bar is made to match the record.
      let layout = model.config.activeProfile.layout
      if canArrange, !layout.isEmpty {
        _ = await coordinator.apply(layout, newItemPlacement: model.config.general.newItemPlacement)
        store.refresh()
        normalizedSignature = store.hiddenSectionsSignature
      } else if let work = normalizationBeforeHiding() {
        await work()
      }
      // From here on the record follows the bar: an item the owner drags by hand, or moves from
      // the list, is written into the profile. Not earlier, or the first read after launch,
      // which shows the bar before it has been put right, would replace the record.
      store.onSectionsKnown = { [weak self] hidden, alwaysHidden in
        guard let self, self.model.config.shelf.hidesItems, !self.coordinator.isApplying,
          self.model.config.triggers.isEmpty
        else { return }
        var layout = self.model.config.activeProfile.layout
        guard layout.hidden != hidden || layout.alwaysHidden != alwaysHidden else { return }
        let tucked = Set(hidden + alwaysHidden)
        layout.hidden = hidden
        layout.alwaysHidden = alwaysHidden
        layout.shown.removeAll { tucked.contains($0) }
        self.model.config.activeProfile.layout = layout
      }
      store.revealStateChanged(to: reveal.state)
      reveal.applyCurrentState()
      store.scheduleRefresh(after: .seconds(1))
    }
  }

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
      strategy: store.strategy.rawValue,
      reveal: reveal.state,
      hiddenDividerLength: dividers.lengths.hidden,
      alwaysHiddenDividerLength: dividers.lengths.alwaysHidden,
      barCount: store.bars.count,
      order: store.items.map(\.id.description),
      shown: describe(store.sections.shown),
      hidden: describe(store.sections.hidden),
      alwaysHidden: describe(store.sections.alwaysHidden),
      blocked: notch.blocked.map(\.id.description),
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
      crashReports: CrashReports.count(),
      lastRevealMilliseconds: dividers.lastRevealMilliseconds
    )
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
