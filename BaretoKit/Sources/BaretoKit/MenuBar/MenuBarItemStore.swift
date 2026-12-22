import AppKit
import Combine

/// The live list of menu bar items.
@MainActor
public final class MenuBarItemStore: ObservableObject {
  @Published public private(set) var items: [MenuBarItem] = []
  @Published public private(set) var bars: [DisplayBar] = []
  @Published public private(set) var lastRefresh: Date?

  private let accessibility: any AccessibilityReading
  private let apps: any RunningAppsProviding
  public let source: BarSource
  private let mainDisplayFrame: () -> CGRect
  private var workspaceObservers: [NSObjectProtocol] = []
  private var pendingRefresh: Task<Void, Never>?

  public init(
    accessibility: any AccessibilityReading,
    apps: any RunningAppsProviding,
    source: BarSource,
    mainDisplayFrame: @escaping () -> CGRect = { CGDisplayBounds(CGMainDisplayID()) }
  ) {
    self.accessibility = accessibility
    self.apps = apps
    self.source = source
    self.mainDisplayFrame = mainDisplayFrame
  }

  /// How long the last read of the bar took, in milliseconds.
  public private(set) var lastRefreshMilliseconds: Double = 0

  /// Replaces what was read with made-up items, for the demo screenshots (`--demo-shots`).
  func showDemoItems(_ demo: [MenuBarItem]) {
    demoItems = demo
    items = demo
    lastRefresh = Date()
  }

  private var demoItems: [MenuBarItem]?

  public func refresh() {
    if let demoItems {
      items = demoItems
      return
    }
    let started = DispatchTime.now().uptimeNanoseconds
    defer { lastRefreshMilliseconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000 }
    let raws: [RawMenuItem]
    switch source {
    case .agent:
      bars = readAgentBars()
      raws = primaryBar(of: bars)?.items ?? []
    case .extras:
      raws = readExtras()
      bars = [DisplayBar(frame: mainDisplayFrame(), items: raws)]
    }
    let identified = ItemIdentity.identify(raws)
    if identified != items { items = identified }
    lastRefresh = Date()
  }

  /// Where `id` sits in the menu bar of `screen`. Every display has its own copy of the bar
  /// with its own positions, so a panel shown on one display must not be placed by another's.
  public func frame(of id: MenuItemID, on screen: BarScreen) -> CGRect? {
    items(on: screen).first { $0.id == id && $0.isOnScreen }?.frame
  }

  /// The items in the menu bar of `screen`, leftmost first.
  public func items(on screen: BarScreen) -> [MenuBarItem] {
    guard let bar = bars.first(where: { $0.frame.intersects(screen.barRect) }) else { return [] }
    return ItemIdentity.identify(bar.items)
  }

  /// Where to send an accessibility action for `item`. On macOS 27 items live in the agent's
  /// tree; before that, in the owning app's extras menu bar.
  public func pressTarget(for item: MenuBarItem) -> (pid: Int32, root: AXRoot, path: [Int]) {
    switch source {
    case .agent:
      let agent = apps.apps().first { $0.bundleID == MenuBarTreeParser.agentBundleID }
      return (agent?.pid ?? item.pid, .application, item.path)
    case .extras:
      return (item.pid, .extrasMenuBar, item.path)
    }
  }

  /// Where an item's menu can be read and its entries pressed. On macOS 27 the agent's slot holds
  /// only the button; the menu hangs off the item in the owning app's own extras bar, and can be
  /// read there without opening it.
  public func menuTarget(for item: MenuBarItem) -> (pid: Int32, root: AXRoot, path: [Int]) {
    guard source == .agent else { return pressTarget(for: item) }
    let extras = accessibility.snapshot(pid: item.pid, root: .extrasMenuBar, maxDepth: 1)?.children ?? []
    let base = item.id.key.split(separator: "#").first.map(String.init)
    let index =
      extras.firstIndex { $0.identifier != nil && $0.identifier == base }
      ?? min(items.filter { $0.pid == item.pid }.firstIndex { $0.id == item.id } ?? 0, max(extras.count - 1, 0))
    return (item.pid, .extrasMenuBar, [index])
  }

  /// Coalesces bursts of system notifications (an app launching posts several) into one read.
  public func scheduleRefresh(after delay: Duration = .milliseconds(400)) {
    pendingRefresh?.cancel()
    pendingRefresh = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled else { return }
      self?.refresh()
    }
  }

  public func startObserving() {
    guard workspaceObservers.isEmpty else { return }
    let center = NSWorkspace.shared.notificationCenter
    let names = [
      NSWorkspace.didLaunchApplicationNotification,
      NSWorkspace.didTerminateApplicationNotification,
    ]
    for name in names {
      workspaceObservers.append(
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
          Task { @MainActor in self?.scheduleRefresh(after: .seconds(1)) }
        }
      )
    }
    workspaceObservers.append(
      NotificationCenter.default.addObserver(
        forName: NSApplication.didChangeScreenParametersNotification,
        object: nil,
        queue: .main
      ) { [weak self] _ in
        Task { @MainActor in self?.scheduleRefresh(after: .seconds(1)) }
      }
    )
  }

  private func readAgentBars() -> [DisplayBar] {
    guard let agent = apps.apps().first(where: { $0.bundleID == MenuBarTreeParser.agentBundleID }),
      // Three levels reach each slot's content. Going deeper would walk into whole apps:
      // a slot can hold its owner's application element.
      let tree = accessibility.snapshot(pid: agent.pid, root: .application, maxDepth: 3)
    else { return [] }
    return MenuBarTreeParser.parseAgent(
      tree: tree,
      agentPID: agent.pid,
      appInfo: { [apps] pid in apps.info(pid: pid) },
      extras: { [accessibility] pid in accessibility.snapshot(pid: pid, root: .extrasMenuBar, maxDepth: 1) }
    )
  }

  private func readExtras() -> [RawMenuItem] {
    let extras = apps.apps().compactMap { app -> (app: RunningAppInfo, tree: AXSnapshot)? in
      guard let tree = accessibility.snapshot(pid: app.pid, root: .extrasMenuBar, maxDepth: 1) else { return nil }
      return (app, tree)
    }
    return MenuBarTreeParser.parseExtras(extras)
  }

  /// Every display holds the same items in the same order, but a narrow or notched display
  /// overflows some and loses their positions. Items are read from the bar with the most
  /// items still in place; the main display wins a tie because it is the one the user arranges.
  private func primaryBar(of bars: [DisplayBar]) -> DisplayBar? {
    let main = mainDisplayFrame()
    func isMain(_ bar: DisplayBar) -> Bool { bar.frame.intersects(main) && abs(bar.frame.minX - main.minX) < 1 }
    func placed(_ bar: DisplayBar) -> Int { bar.items.count { $0.isOnScreen } }
    return bars.max { (placed($0), isMain($0) ? 1 : 0) < (placed($1), isMain($1) ? 1 : 0) }
  }
}
