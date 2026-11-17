import AppKit
import Combine

/// The live list of menu bar items and the section each one sits in.
@MainActor
public final class MenuBarItemStore: ObservableObject {
  @Published public private(set) var items: [MenuBarItem] = []
  @Published public private(set) var sections = SectionResolver.Result()
  @Published public private(set) var bars: [DisplayBar] = []
  @Published public private(set) var lastRefresh: Date?

  private let accessibility: any AccessibilityReading
  private let apps: any RunningAppsProviding
  public let strategy: HidingStrategy
  private let mainDisplayFrame: () -> CGRect
  private var workspaceObservers: [NSObjectProtocol] = []
  private var pendingRefresh: Task<Void, Never>?

  public init(
    accessibility: any AccessibilityReading,
    apps: any RunningAppsProviding,
    strategy: HidingStrategy,
    mainDisplayFrame: @escaping () -> CGRect = { CGDisplayBounds(CGMainDisplayID()) }
  ) {
    self.accessibility = accessibility
    self.apps = apps
    self.strategy = strategy
    self.mainDisplayFrame = mainDisplayFrame
  }

  public func refresh() {
    let raws: [RawMenuItem]
    switch strategy {
    case .overflow:
      bars = readAgentBars()
      raws = primaryBar(of: bars)?.items ?? []
    case .pushOffScreen:
      raws = readExtras()
      bars = [DisplayBar(frame: mainDisplayFrame(), items: raws)]
    }
    let identified = ItemIdentity.identify(raws)
    if identified != items { items = identified }
    let resolved = SectionResolver.resolve(identified)
    if resolved != sections { sections = resolved }
    lastRefresh = Date()
  }

  /// Where to send an accessibility action for `item`. On macOS 27 items live in the agent's
  /// tree; before that, in the owning app's extras menu bar.
  public func pressTarget(for item: MenuBarItem) -> (pid: Int32, root: AXRoot, path: [Int]) {
    switch strategy {
    case .overflow:
      let agent = apps.apps().first { $0.bundleID == MenuBarTreeParser.agentBundleID }
      return (agent?.pid ?? item.pid, .application, item.path)
    case .pushOffScreen:
      return (item.pid, .extrasMenuBar, item.path)
    }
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
      let tree = accessibility.snapshot(pid: agent.pid, root: .application, maxDepth: 8)
    else { return [] }
    return MenuBarTreeParser.parseAgent(tree: tree, agentPID: agent.pid) { [apps] pid in apps.info(pid: pid) }
  }

  private func readExtras() -> [RawMenuItem] {
    let extras = apps.apps().compactMap { app -> (app: RunningAppInfo, tree: AXSnapshot)? in
      guard let tree = accessibility.snapshot(pid: app.pid, root: .extrasMenuBar, maxDepth: 1) else { return nil }
      return (app, tree)
    }
    return MenuBarTreeParser.parseExtras(extras)
  }

  /// Every display shows the same items in the same order, so one bar is enough to resolve
  /// sections. The main display's bar is preferred because it is the one the user arranges.
  private func primaryBar(of bars: [DisplayBar]) -> DisplayBar? {
    let main = mainDisplayFrame()
    return bars.first { $0.frame.intersects(main) && abs($0.frame.minX - main.minX) < 1 } ?? bars.first
  }
}
