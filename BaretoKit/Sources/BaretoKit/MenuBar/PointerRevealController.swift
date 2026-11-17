import AppKit

/// Feeds real pointer events into `PointerRevealTracker` and carries out what it decides.
///
/// Event monitors are installed only for what the current settings need. Pointer movement is
/// watched only while a hover feature is on or something is revealed, so an idle app with the
/// defaults does no work when the pointer moves.
@MainActor
final class PointerRevealController {
  struct Needs: Equatable {
    var movement = false
    var scroll = false
    var presses = false
  }

  private var tracker = PointerRevealTracker()
  private var needs = Needs()
  private var monitors: [Any] = []
  private let hoverTimer = SystemRehideTimer()
  private let screens: () -> [BarScreen]
  private let onReveal: () -> Void
  private let onInteraction: (Bool) -> Void
  private let onPressOutsideBar: () -> Void

  init(
    screens: @escaping () -> [BarScreen] = { BarScreens.current() },
    onReveal: @escaping () -> Void,
    onInteraction: @escaping (Bool) -> Void,
    onPressOutsideBar: @escaping () -> Void
  ) {
    self.screens = screens
    self.onReveal = onReveal
    self.onInteraction = onInteraction
    self.onPressOutsideBar = onPressOutsideBar
  }

  func update(general: GeneralSettings, secondaryBar: SecondaryBarSettings, revealState: RevealState) {
    let hover = general.revealOnHover || (secondaryBar.enabled && secondaryBar.showOnHover)
    tracker.revealOnHover = hover
    tracker.hoverDelay = general.hoverDelay
    tracker.revealOnScroll = general.revealOnScroll
    let wanted = Needs(
      movement: hover || revealState.isAnythingShown,
      scroll: general.revealOnScroll,
      presses: revealState.isAnythingShown
    )
    guard wanted != needs else { return }
    needs = wanted
    reinstallMonitors()
  }

  private func reinstallMonitors() {
    monitors.forEach(NSEvent.removeMonitor)
    monitors.removeAll()
    var mask: NSEvent.EventTypeMask = []
    if needs.movement { mask.insert([.mouseMoved, .leftMouseDragged]) }
    if needs.scroll { mask.insert(.scrollWheel) }
    if needs.presses { mask.insert(.leftMouseDown) }
    guard !mask.isEmpty else { return }
    // Global monitors see events headed for other apps; the local one covers Bareto's own windows.
    if let global = NSEvent.addGlobalMonitorForEvents(
      matching: mask,
      handler: { [weak self] event in
        MainActor.assumeIsolated { self?.handle(event) }
      })
    {
      monitors.append(global)
    }
    if let local = NSEvent.addLocalMonitorForEvents(
      matching: mask,
      handler: { [weak self] event in
        MainActor.assumeIsolated { self?.handle(event) }
        return event
      })
    {
      monitors.append(local)
    }
  }

  private func handle(_ event: NSEvent) {
    let point = BarScreens.pointerLocation
    let input: PointerInput
    switch event.type {
    case .mouseMoved, .leftMouseDragged: input = .moved(point)
    case .scrollWheel: input = .scrolled(point, deltaY: event.scrollingDeltaY)
    case .leftMouseDown: input = .pressed(point)
    default: return
    }
    let barScreens = screens()
    if case .pressed = input, !NotchGeometry.isInBar(point, screens: barScreens) { onPressOutsideBar() }
    perform(tracker.handle(input, screens: barScreens))
  }

  private func perform(_ actions: [PointerRevealAction]) {
    for action in actions {
      switch action {
      case .reveal: onReveal()
      case .interactionBegan: onInteraction(true)
      case .interactionEnded: onInteraction(false)
      case .startHoverTimer(let delay):
        hoverTimer.start(after: delay) { [weak self] in
          guard let self else { return }
          self.perform(self.tracker.handle(.hoverTimerFired, screens: self.screens()))
        }
      case .cancelHoverTimer: hoverTimer.cancel()
      }
    }
  }
}
