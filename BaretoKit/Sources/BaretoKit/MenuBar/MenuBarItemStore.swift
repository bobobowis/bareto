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

  /// How long the last read of the bar took, in milliseconds.
  public private(set) var lastRefreshMilliseconds: Double = 0

  public func refresh() {
    let started = DispatchTime.now().uptimeNanoseconds
    defer { lastRefreshMilliseconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000 }
    let raws: [RawMenuItem]
    switch strategy {
    case .overflow:
      bars = readAgentBars()
      raws = primaryBar(of: bars)?.items ?? []
    case .pushOffScreen:
      raws = readExtras()
      bars = [DisplayBar(frame: mainDisplayFrame(), items: raws)]
    }
    var identified = ItemIdentity.identify(raws)
    var resolved = SectionResolver.resolve(identified)
    if strategy == .overflow, !identified.isEmpty { recallOverflowed(&identified, &resolved) }
    if identified != items { items = identified }
    if resolved != sections { sections = resolved }
    lastRefresh = Date()
  }

  /// Called when a settled read changes what the hidden sections are known to hold, so it can be
  /// saved: after a relaunch the system puts Bareto's markers back only roughly, and positions
  /// alone no longer say which items the user had hidden.
  public var onSectionsKnown: ((_ hidden: [MenuItemID], _ alwaysHidden: [MenuItemID]) -> Void)?
  private var lastReported: ([MenuItemID], [MenuItemID]) = ([], [])

  /// What the hidden sections are known to hold right now.
  public var knownSections: (hidden: [MenuItemID], alwaysHidden: [MenuItemID]) {
    (remembered.hidden.map(\.id), remembered.alwaysHidden.map(\.id))
  }

  /// Names Bareto's own boundary item from the width of its slot (see `StatusItemDividers`).
  public var ownKey: ((CGFloat) -> String?)?

  /// What the hidden sections held the last time they were on view.
  private var remembered = SectionResolver.Result()

  /// On macOS 27 a hidden item is not merely off-screen: once a wide divider group pushes it out,
  /// it leaves the system's tree altogether. The sections are therefore filled in from what was
  /// there when they were last revealed, for as long as the owning app keeps running.
  private func recallOverflowed(_ identified: inout [MenuBarItem], _ resolved: inout SectionResolver.Result) {
    let live = Dictionary(identified.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    /// What a section is known to hold, as it stands now: the live item when it is in the bar,
    /// otherwise a copy marked off-screen for as long as its app runs. Anything else the bar
    /// currently places in the section follows.
    func known(_ remembered: [MenuBarItem], plus placed: [MenuBarItem]) -> [MenuBarItem] {
      var result = remembered.compactMap { item -> MenuBarItem? in
        if let current = live[item.id] { return current }
        guard apps.info(pid: item.pid) != nil else { return nil }
        var copy = item
        copy.isOnScreen = false
        return copy
      }
      let ids = Set(result.map(\.id))
      result += placed.filter { !ids.contains($0.id) }
      return result
    }
    // A section is only taken at face value once it has been on view for a moment, with its
    // divider recognizable. While hidden, while the bar is still animating, or while a divider
    // is changing width (and so cannot be told apart), what was known before stands: an item
    // never leaves a hidden section on the strength of such a read.
    let dividerKnown = identified.contains { $0.baretoKind == .hiddenDivider }
    let settled = Date().timeIntervalSince(revealStateChangedAt) > Self.settleTime
    let hiddenOnView = revealState.hiddenShown && settled && dividerKnown
    let alwaysHiddenOnView = hiddenOnView && revealState.alwaysHiddenShown
    if alwaysHiddenOnView {
      remembered.alwaysHidden = resolved.alwaysHidden
    } else {
      resolved.alwaysHidden = known(remembered.alwaysHidden, plus: dividerKnown ? resolved.alwaysHidden : [])
    }
    let alwaysHiddenIDs = Set(resolved.alwaysHidden.map(\.id))
    if hiddenOnView {
      resolved.hidden.removeAll { alwaysHiddenIDs.contains($0.id) }
      remembered.hidden = resolved.hidden
    } else {
      resolved.hidden = known(remembered.hidden, plus: dividerKnown ? resolved.hidden : [])
        .filter { !alwaysHiddenIDs.contains($0.id) }
    }
    let nowKnown = (remembered.hidden.map(\.id), remembered.alwaysHidden.map(\.id))
    if nowKnown != lastReported {
      lastReported = nowKnown
      onSectionsKnown?(nowKnown.0, nowKnown.1)
    }
    let tucked = alwaysHiddenIDs.union(resolved.hidden.map(\.id))
    resolved.shown.removeAll { tucked.contains($0.id) }
    identified.insert(contentsOf: (resolved.alwaysHidden + resolved.hidden).filter { live[$0.id] == nil }, at: 0)
  }

  static let settleTime: TimeInterval = 0.6
  /// What the dividers are currently showing. The store cannot tell this from the bar alone.
  public private(set) var revealState = RevealState(hiddenShown: true, alwaysHiddenShown: true)
  private var revealStateChangedAt = Date.distantPast

  public func revealStateChanged(to state: RevealState, at date: Date = Date()) {
    revealState = state
    revealStateChangedAt = date
  }

  /// Order of the hidden sections, to notice when the user has rearranged them by hand.
  public var hiddenSectionsSignature: [MenuItemID] {
    sections.alwaysHidden.map(\.id) + [BaretoItems.alwaysHiddenDivider] + sections.hidden.map(\.id)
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

  /// Where an item's menu can be read and its entries pressed. On macOS 27 the agent's slot holds
  /// only the button; the menu hangs off the item in the owning app's own extras bar, and can be
  /// read there without opening it.
  public func menuTarget(for item: MenuBarItem) -> (pid: Int32, root: AXRoot, path: [Int]) {
    guard strategy == .overflow else { return pressTarget(for: item) }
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
      extras: { [accessibility] pid in accessibility.snapshot(pid: pid, root: .extrasMenuBar, maxDepth: 1) },
      ownKey: { [ownKey] width in ownKey?(width) }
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
  /// overflows some and loses their positions. Sections are resolved from the bar with the most
  /// items still in place; the main display wins a tie because it is the one the user arranges.
  private func primaryBar(of bars: [DisplayBar]) -> DisplayBar? {
    let main = mainDisplayFrame()
    func isMain(_ bar: DisplayBar) -> Bool { bar.frame.intersects(main) && abs(bar.frame.minX - main.minX) < 1 }
    func placed(_ bar: DisplayBar) -> Int { bar.items.count { $0.isOnScreen } }
    return bars.max { (placed($0), isMain($0) ? 1 : 0) < (placed($1), isMain($1) ? 1 : 0) }
  }
}
