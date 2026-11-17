import AppKit
import Combine
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
  private var model: AppModel!
  private var store: MenuBarItemStore!
  private var dividers: StatusItemDividers!
  private var reveal: RevealController!
  private var hotkeys: HotkeyCenter!
  private var layoutEditor: LayoutEditorModel!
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
      accessibility: environment.accessibility, apps: environment.runningApps, strategy: strategy)

    // The icon is created first so that it ends up right of both dividers, in the shown section.
    statusItem = AppStatusItemController(
      actions: .init(
        toggleHidden: { [weak self] in self?.reveal.send(.toggleHidden) },
        toggleAlwaysHidden: { [weak self] in self?.reveal.send(.toggleAlwaysHidden) },
        openSettings: { [weak self] in self?.settingsWindow.show() },
        quit: { NSApp.terminate(nil) }
      ),
      revealOnClick: { [weak self] in self?.model.config.general.revealOnClick ?? true },
      revealState: { [weak self] in self?.reveal.state ?? .collapsed }
    )
    dividers = StatusItemDividers(strategy: strategy)
    reveal = RevealController(dividers: dividers, timer: SystemRehideTimer(), settings: model.config.general)
    reveal.onStateChange = { [weak self] _ in self?.store.scheduleRefresh() }
    hotkeys = HotkeyCenter(reveal: reveal)

    let coordinator = LayoutCoordinator(
      store: store,
      mover: DragItemMover(pointer: SystemPointerEvents()),
      reveal: reveal
    )
    layoutEditor = LayoutEditorModel(
      model: model,
      store: store,
      coordinator: coordinator,
      images: ItemImageProvider(capture: SystemScreenRegionCapture())
    )

    settingsWindow = SettingsWindowController { [model, store, reveal, layoutEditor] view in
      AnyView(
        view
          .environmentObject(model!)
          .environmentObject(store!)
          .environmentObject(reveal!)
          .environmentObject(layoutEditor!)
          .environmentObject(layoutEditor!.images)
      )
    }
    onboardingWindow = OnboardingWindowController(model: model)

    model.$config
      .map(\.general)
      .removeDuplicates()
      .sink { [weak self] general in self?.reveal.update(settings: general) }
      .store(in: &subscriptions)
    model.$grantedPermissions
      .removeDuplicates()
      .sink { [weak self] _ in self?.store.scheduleRefresh() }
      .store(in: &subscriptions)
    NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
      .sink { [weak self] _ in self?.dividers.displaysChanged() }
      .store(in: &subscriptions)

    store.startObserving()
    store.scheduleRefresh(after: .seconds(1))

    if !model.config.hasCompletedOnboarding || !model.hasRequiredPermissions {
      onboardingWindow.show()
    }
    Log.app.info("Bareto launched, hiding strategy \(strategy.rawValue, privacy: .public)")
  }

  public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    settingsWindow.show()
    return false
  }

  public func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls { handle(url) }
  }

  private func handle(_ url: URL) {
    guard url.scheme == "bareto" else { return }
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
    case "settings":
      let pane = query.first { $0.name == "pane" }?.value.flatMap(SettingsPane.init(rawValue:))
      settingsWindow.show(pane: pane)
    case "toggle":
      reveal.send(.toggleHidden)
    case "reveal":
      reveal.send(query.contains { $0.name == "all" } ? .toggleAlwaysHidden : .showHidden)
    case "hide":
      reveal.send(.hideAll)
    default:
      Log.app.error("Unhandled URL: \(url.absoluteString, privacy: .public)")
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
    return DiagnosticsSnapshot.MenuBar(
      strategy: store.strategy.rawValue,
      reveal: reveal.state,
      hiddenDividerLength: dividers.lengths.hidden,
      alwaysHiddenDividerLength: dividers.lengths.alwaysHidden,
      barCount: store.bars.count,
      order: store.items.map(\.id.description),
      shown: describe(store.sections.shown),
      hidden: describe(store.sections.hidden),
      alwaysHidden: describe(store.sections.alwaysHidden)
    )
  }
}
