import AppKit

/// Covers the hidden part of the menu bar on every display and owns the markers that say where
/// that part ends. Nothing in the bar is moved and no input is synthesized.
@MainActor
final class CurtainController: NSObject {
  private let store: MenuBarItemStore
  private let capture: any BarBackdropCapturing
  private var settings = CurtainSettings()
  private(set) var state: CurtainState = .closed

  private var marker: NSStatusItem?
  private var alwaysHiddenMarker: NSStatusItem?
  private var covers: [(screen: BarScreen, window: CoverWindow)] = []
  private var backdrops: [(screen: BarScreen, image: CGImage)] = []
  private var captureTask: Task<Void, Never>?
  private var hoverTask: Task<Void, Never>?
  private var rehideTimer: Timer?
  private var backdropTimer: Timer?
  private var observers: [NSObjectProtocol] = []
  /// How often the marker has been seen to move, for diagnostics.
  private var markerMoves = 0
  private var dragWatch: Timer?

  /// How often the picture behind the cover is taken again while a cover is up. Wallpapers that
  /// change through the day post no notification.
  private static let backdropInterval: TimeInterval = 300
  private static let hoverDelay: Duration = .milliseconds(350)

  init(store: MenuBarItemStore, capture: any BarBackdropCapturing) {
    self.store = store
    self.capture = capture
    super.init()
  }

  // MARK: - Inputs

  func update(_ settings: CurtainSettings) {
    guard settings != self.settings else { return }
    let wasEnabled = self.settings.enabled
    self.settings = settings
    syncMarkers()
    if settings.enabled, !wasEnabled {
      state = .closed
      startObserving()
      store.scheduleRefresh(after: .milliseconds(300))
    } else if !settings.enabled {
      stopObserving()
    }
    updateMarkerImage()
    scheduleRehide()
    layout()
    refreshBackdrops()
  }

  func toggle() { setState(state.toggled) }

  func toggleAll() { setState(state.toggledAll) }

  #if DEBUG
    func useStandInMarker(_ bundleID: String?) {
      standInMarker = bundleID
      layout()
    }
  #endif

  /// The items were read again.
  func barsChanged() { layout() }

  func screensChanged() {
    backdrops = []
    layout()
    refreshBackdrops()
  }

  /// Something that shows through the menu bar changed: the bar's style, the wallpaper.
  func backdropChanged() { refreshBackdrops(after: .milliseconds(400)) }

  var diagnostics: [String] {
    guard settings.enabled else { return ["off"] }
    let windows = covers.map { entry in
      let frame = entry.window.isVisible ? "\(BarScreens.flip(entry.window.frame))" : "none"
      return "display@\(Int(entry.screen.frame.minX)): cover=\(frame) picture=\(entry.window.hasPicture)"
    }
    return ["state=\(state.rawValue) shift=\(liveShift) markerMoves=\(markerMoves)"] + windows
  }

  // MARK: - State

  private func setState(_ new: CurtainState) {
    guard settings.enabled, new != state else { return }
    state = new
    updateMarkerImage()
    scheduleRehide()
    layout()
    // Items may have been dragged about while they were on view.
    store.scheduleRefresh(after: .milliseconds(50))
    if new != .allShown { refreshBackdrops() }
  }

  private func scheduleRehide() {
    rehideTimer?.invalidate()
    rehideTimer = nil
    guard settings.enabled, state != .closed, settings.rehideDelay > 0 else { return }
    rehideTimer = Timer.scheduledTimer(withTimeInterval: settings.rehideDelay, repeats: false) { [weak self] _ in
      Task { @MainActor in self?.rehideTimerFired() }
    }
  }

  private func rehideTimerFired() {
    // Not while the pointer is in the bar: the user may be about to click or drag an item.
    if NotchGeometry.isInBar(BarScreens.pointerLocation, screens: BarScreens.current()) {
      scheduleRehide()
    } else {
      setState(.closed)
    }
  }

  // MARK: - Markers

  private func syncMarkers() {
    if settings.enabled, marker == nil {
      marker = makeMarker(BaretoItems.hiddenMarker, action: #selector(markerClicked))
      marker?.button?.toolTip = "Show or hide the hidden items. Option-click shows the always-hidden ones too."
    } else if !settings.enabled, let item = marker {
      NSStatusBar.system.removeStatusItem(item)
      marker = nil
    }
    let wantsInner = settings.enabled && settings.alwaysHidden
    if wantsInner, alwaysHiddenMarker == nil {
      let item = makeMarker(BaretoItems.alwaysHiddenMarker, action: #selector(innerMarkerClicked))
      item.button?.image = NSImage(
        systemSymbolName: "poweron", accessibilityDescription: "Always-hidden items end here")
      item.button?.image?.isTemplate = true
      item.button?.toolTip = "Items left of this stay hidden."
      alwaysHiddenMarker = item
    } else if !wantsInner, let item = alwaysHiddenMarker {
      NSStatusBar.system.removeStatusItem(item)
      alwaysHiddenMarker = nil
    }
  }

  private func makeMarker(_ id: MenuItemID, action: Selector) -> NSStatusItem {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.autosaveName = "\(BaretoItems.bundleID).\(id.key)"
    item.behavior = []
    if let button = item.button {
      button.setAccessibilityIdentifier(id.key)
      button.target = self
      button.action = action
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
    return item
  }

  private func updateMarkerImage() {
    guard let button = marker?.button else { return }
    let closed = state == .closed
    let label = closed ? "Show hidden items" : "Hide hidden items"
    button.image = NSImage(systemSymbolName: closed ? "chevron.left" : "chevron.right", accessibilityDescription: label)
    button.image?.isTemplate = true
    button.setAccessibilityLabel(label)
  }

  @objc private func markerClicked() {
    let event = NSApp.currentEvent
    if event?.type == .rightMouseUp || event?.modifierFlags.contains(.option) == true {
      toggleAll()
    } else {
      toggle()
    }
  }

  @objc private func innerMarkerClicked() { toggleAll() }

  // MARK: - Following the bar

  private func startObserving() {
    guard observers.isEmpty else { return }
    let center = NotificationCenter.default
    // The marker's window moves whenever anything to its right changes width or the user
    // drags it. That is the cue to follow at once and to read the bar again.
    for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
      observers.append(
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
          let window = (note.object as AnyObject?).map(ObjectIdentifier.init)
          Task { @MainActor in self?.windowMoved(window) }
        }
      )
    }
    let workspace = NSWorkspace.shared.notificationCenter
    for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification] {
      observers.append(
        workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
          Task { @MainActor in self?.backdropChanged() }
        }
      )
    }
    observers.append(
      DistributedNotificationCenter.default().addObserver(
        forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main
      ) { [weak self] _ in
        Task { @MainActor in self?.backdropChanged() }
      }
    )
  }

  private func stopObserving() {
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
      DistributedNotificationCenter.default().removeObserver(observer)
    }
    observers = []
  }

  private func windowMoved(_ window: ObjectIdentifier?) {
    guard let own = marker?.button?.window, window == ObjectIdentifier(own) else { return }
    markerMoves += 1
    followMarker()
  }

  /// Moves the covers with the marker and reads the bar again, but never in the middle of a
  /// drag: while a mouse button is down the user may be rearranging the bar, and Bareto keeps
  /// its hands off until they let go.
  private func followMarker() {
    dragWatch?.invalidate()
    dragWatch = nil
    guard NSEvent.pressedMouseButtons == 0 else {
      dragWatch = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in
        Task { @MainActor in self?.followMarker() }
      }
      return
    }
    layout()
    store.scheduleRefresh(after: .milliseconds(120))
  }

  /// How far the marker has moved since the bar was last read. The hidden items move with it,
  /// so until the next read the covers are shifted by as much.
  private var liveShift: CGFloat {
    guard let window = marker?.button?.window else { return 0 }
    let live = BarScreens.flip(window.frame)
    guard let screen = BarScreens.current().first(where: { $0.barRect.intersects(live) }),
      let read = store.frame(of: BaretoItems.hiddenMarker, on: screen)
    else { return 0 }
    let shift = live.minX - read.minX
    return abs(shift) < 0.5 ? 0 : shift
  }

  // MARK: - Covers

  private func layout() {
    let screens = settings.enabled ? BarScreens.current() : []
    if screens != covers.map(\.screen) {
      covers.forEach { $0.window.orderOut(nil) }
      covers = screens.map { screen in
        let window = CoverWindow()
        window.onHover = { [weak self] inside in self?.hoverChanged(inside) }
        return (screen, window)
      }
    }
    let shift = liveShift
    var anyVisible = false
    for entry in covers {
      let range = CurtainLayout.cover(items: items(on: entry.screen), state: state, alwaysHidden: settings.alwaysHidden)
      guard let range, range.upperBound - range.lowerBound >= 1 else {
        entry.window.orderOut(nil)
        continue
      }
      let rect = CGRect(
        x: range.lowerBound + shift,
        y: entry.screen.frame.minY,
        width: range.upperBound - range.lowerBound,
        height: entry.screen.barHeight
      )
      entry.window.place(at: rect, on: entry.screen, picture: backdrop(for: entry.screen))
      anyVisible = true
    }
    if anyVisible, backdropTimer == nil {
      backdropTimer = Timer.scheduledTimer(withTimeInterval: Self.backdropInterval, repeats: true) { [weak self] _ in
        Task { @MainActor in self?.refreshBackdrops() }
      }
    } else if !anyVisible {
      backdropTimer?.invalidate()
      backdropTimer = nil
    }
  }

  #if DEBUG
    /// Stands in for the marker, so the cover can be checked before anyone has dragged the
    /// marker into place. Set through `bareto://curtain-test?marker=<bundle ID>`.
    var standInMarker: String?
  #endif

  private func items(on screen: BarScreen) -> [MenuBarItem] {
    let items = store.items(on: screen)
    #if DEBUG
      if let standIn = standInMarker {
        return items.filter { $0.id != BaretoItems.hiddenMarker }.map { item in
          guard item.id.bundleID == standIn else { return item }
          return MenuBarItem(
            id: BaretoItems.hiddenMarker, title: item.title, ownerName: item.ownerName, pid: item.pid,
            frame: item.frame, baretoKind: .marker, path: item.path, isOnScreen: item.isOnScreen)
        }
      }
    #endif
    return items
  }

  private func backdrop(for screen: BarScreen) -> CGImage? {
    backdrops.first { $0.screen == screen }?.image
  }

  private func refreshBackdrops(after delay: Duration = .zero) {
    captureTask?.cancel()
    guard settings.enabled else {
      backdrops = []
      return
    }
    captureTask = Task { [weak self] in
      if delay > .zero { try? await Task.sleep(for: delay) }
      guard let self, !Task.isCancelled else { return }
      var fresh: [(screen: BarScreen, image: CGImage)] = []
      for screen in BarScreens.current() {
        if let image = await self.capture.backdrop(of: screen.barRect) { fresh.append((screen, image)) }
      }
      guard !Task.isCancelled else { return }
      self.backdrops = fresh
      self.layout()
    }
  }

  private func hoverChanged(_ inside: Bool) {
    hoverTask?.cancel()
    guard inside, settings.revealOnHover, state == .closed else { return }
    hoverTask = Task { [weak self] in
      try? await Task.sleep(for: Self.hoverDelay)
      guard !Task.isCancelled, let self, self.state == .closed else { return }
      self.setState(.hiddenShown)
    }
  }
}

/// One display's cover: a window just above the menu bar that shows the bar's own background
/// and takes the clicks meant for what is underneath.
private final class CoverWindow: NSPanel {
  var onHover: ((Bool) -> Void)?
  private let cover = CoverView()

  var hasPicture: Bool { cover.hasPicture }

  init() {
    super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    // Like the style overlay, it stays out of other apps' full-screen spaces.
    collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    contentView = cover
    cover.onHover = { [weak self] inside in self?.onHover?(inside) }
    setAccessibilityLabel("Hidden menu bar items")
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  /// AppKit would push a window that overlaps the menu bar down below it.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

  func place(at rect: CGRect, on screen: BarScreen, picture: CGImage?) {
    let frame = BarScreens.flip(rect)
    if frame != self.frame { setFrame(frame, display: true) }
    cover.show(picture, stripWidth: screen.frame.width, offset: rect.minX - screen.frame.minX)
    if !isVisible { orderFrontRegardless() }
  }
}

private final class CoverView: NSView {
  var onHover: ((Bool) -> Void)?
  private let pictureLayer = CALayer()
  /// Stands in while there is no picture of the bar's background: without the Screen Recording
  /// permission, and for the moment before the first picture arrives.
  private let blur = NSVisualEffectView()

  var hasPicture: Bool { pictureLayer.contents != nil }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    layer?.masksToBounds = true
    blur.material = .menu
    blur.blendingMode = .behindWindow
    blur.state = .active
    blur.autoresizingMask = [.width, .height]
    blur.frame = bounds
    addSubview(blur)
    pictureLayer.contentsGravity = .resize
    pictureLayer.zPosition = 1
    layer?.addSublayer(pictureLayer)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// `picture` shows the display's whole bar strip; the view is a window onto the part of it
  /// that starts `offset` points in.
  func show(_ picture: CGImage?, stripWidth: CGFloat, offset: CGFloat) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    pictureLayer.contents = picture
    pictureLayer.frame = CGRect(x: -offset, y: 0, width: stripWidth, height: bounds.height)
    CATransaction.commit()
    blur.isHidden = picture != nil
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(
      NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil))
  }

  override func mouseEntered(with event: NSEvent) { onHover?(true) }
  override func mouseExited(with event: NSEvent) { onHover?(false) }

  // Clicks stop here, so a covered item cannot be opened by accident.
  override func mouseDown(with event: NSEvent) {}
  override func rightMouseDown(with event: NSEvent) {}
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
