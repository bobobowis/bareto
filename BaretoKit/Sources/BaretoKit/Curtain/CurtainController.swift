import AppKit

/// Covers the hidden items on every display and owns the marker that shows and hides them.
/// Nothing in the bar is moved and no input is synthesized.
@MainActor
final class CurtainController: NSObject {
  private let store: MenuBarItemStore
  private let capture: any BarBackdropCapturing
  private var settings = CurtainSettings()
  private(set) var state: CurtainState = .closed

  private var marker: NSStatusItem?
  private var covers: [(screen: BarScreen, windows: [CoverWindow])] = []
  private var backdrops: [(screen: BarScreen, image: CGImage)] = []
  private var captureTask: Task<Void, Never>?
  private var hoverTask: Task<Void, Never>?
  private var rehideTimer: Timer?
  private var backdropTimer: Timer?
  private var observers: [NSObjectProtocol] = []
  /// How often the marker has been seen to move, for diagnostics.
  private var markerMoves = 0
  private var dragWatch: Timer?
  private var modifierMonitors: [Any] = []
  /// While ⌘ is held the covers let clicks through and fade, so a covered item can be ⌘-dragged.
  private var passThrough = false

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
    syncMarker()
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
    // Items may have moved since the bar was last read; covers laid out from old frames would
    // stay on the spot where an item used to be.
    if settings.enabled { store.scheduleRefresh(after: .milliseconds(50)) }
  }

  func toggle() { setState(state.toggled) }

  func toggleAll() { setState(state.toggledAll) }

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
      let frames = entry.windows.filter(\.isVisible).map { window in
        let frame = BarScreens.flip(window.frame)
        return "\(Int(frame.minX))+\(Int(frame.width))\(window.hasPicture ? "" : "?")"
      }
      return "display@\(Int(entry.screen.frame.minX)): covers=\(frames.joined(separator: " "))"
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

  // MARK: - Marker

  private func syncMarker() {
    if settings.enabled, marker == nil {
      marker = makeMarker(BaretoItems.hiddenMarker, action: #selector(markerClicked))
      marker?.button?.toolTip = "Show or hide the hidden items. Option-click shows the always-hidden ones too."
      marker?.button?.setAccessibilityTitle("Hidden items")
    } else if !settings.enabled, let item = marker {
      NSStatusBar.system.removeStatusItem(item)
      marker = nil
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
    let flags: (NSEvent) -> Void = { [weak self] event in
      let command = event.modifierFlags.contains(.command)
      Task { @MainActor in self?.commandChanged(command) }
    }
    if let global = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: flags) {
      modifierMonitors.append(global)
    }
    let local = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
      flags(event)
      return event
    }
    if let local {
      modifierMonitors.append(local)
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
    modifierMonitors.forEach(NSEvent.removeMonitor)
    modifierMonitors = []
    setPassThrough(false)
  }

  /// ⌘ alone is pressed all day for shortcuts, so it lifts the covers only with the pointer in the
  /// bar, where a ⌘-drag can start. Pressing ⌘ elsewhere and then moving into the bar counts too:
  /// the cover's hover reports it.
  private func commandChanged(_ down: Bool) {
    setPassThrough(down && NotchGeometry.isInBar(BarScreens.pointerLocation, screens: BarScreens.current()))
  }

  private func setPassThrough(_ on: Bool) {
    guard on != passThrough else { return }
    passThrough = on
    covers.forEach { $0.windows.forEach { $0.setPassThrough(on) } }
    // A ⌘-drag may have moved items about; read the bar again once the key is let go.
    if !on { store.scheduleRefresh(after: .milliseconds(150)) }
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
      covers.forEach { $0.windows.forEach { $0.orderOut(nil) } }
      covers = screens.map { ($0, []) }
    }
    let shift = liveShift
    var anyVisible = false
    for index in covers.indices {
      let screen = covers[index].screen
      let items = store.items(on: screen)
      let markerX = items.first { $0.id == BaretoItems.hiddenMarker && $0.isOnScreen }?.frame.minX
      let ranges = CurtainLayout.covers(items: items, state: state, settings: settings)
        .filter { $0.upperBound - $0.lowerBound >= 1 }
      while covers[index].windows.count < ranges.count {
        let window = CoverWindow()
        window.onHover = { [weak self] inside in self?.hoverChanged(inside) }
        window.setPassThrough(passThrough)
        covers[index].windows.append(window)
      }
      for (window, range) in zip(covers[index].windows, ranges) {
        // What stands left of the marker moves with it; the rest waits for the next read.
        let moves = markerX.map { range.upperBound <= $0 + 1 } ?? false
        let rect = CGRect(
          x: range.lowerBound + (moves ? shift : 0),
          y: screen.frame.minY,
          width: range.upperBound - range.lowerBound,
          // The bar's bottom edge line is drawn by the bar's own window, which the picture
          // cannot include; the cover stops short of it so the line stays unbroken.
          height: screen.barHeight - 1
        )
        window.place(at: rect, on: screen, picture: backdrop(for: screen))
        anyVisible = true
      }
      covers[index].windows.dropFirst(ranges.count).forEach { $0.orderOut(nil) }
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
    if inside, NSEvent.modifierFlags.contains(.command) {
      setPassThrough(true)
      return
    }
    guard inside, settings.revealOnHover, state == .closed else { return }
    hoverTask = Task { [weak self] in
      try? await Task.sleep(for: Self.hoverDelay)
      guard !Task.isCancelled, let self, self.state == .closed else { return }
      self.setState(.hiddenShown)
    }
  }
}

/// One display's cover: a window just above the menu bar that shows the bar's own background
/// and takes the clicks meant for what is underneath, except while ⌘ is held.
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

  /// Lets clicks reach the item underneath and fades the cover so the user sees what they grab.
  func setPassThrough(_ on: Bool) {
    ignoresMouseEvents = on
    alphaValue = on ? 0.25 : 1
  }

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

  // Clicks stop here, so a covered item cannot be opened by accident. Holding ⌘ lets them through
  // (`setPassThrough`), so a covered item can still be ⌘-dragged.
  override func mouseDown(with event: NSEvent) {}
  override func rightMouseDown(with event: NSEvent) {}
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
