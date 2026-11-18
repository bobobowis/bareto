import AppKit

/// Feeds real pointer movement into `PointerHoverTracker` and carries out what it decides.
///
/// The event monitors are installed only while "open on hover" is on, so an idle app with the
/// defaults does no work when the pointer moves.
@MainActor
final class PointerHoverController {
  private var tracker = PointerHoverTracker()
  private var isWatching = false
  private var monitors: [Any] = []
  private var timer: Timer?
  private let screens: () -> [BarScreen]
  private let onOpen: () -> Void

  init(screens: @escaping () -> [BarScreen] = { BarScreens.current() }, onOpen: @escaping () -> Void) {
    self.screens = screens
    self.onOpen = onOpen
  }

  func update(_ settings: SecondaryBarSettings) {
    tracker.hoverDelay = settings.hoverDelay
    let wanted = settings.enabled && settings.showOnHover
    guard wanted != isWatching else { return }
    isWatching = wanted
    monitors.forEach(NSEvent.removeMonitor)
    monitors.removeAll()
    timer?.invalidate()
    tracker = PointerHoverTracker(hoverDelay: settings.hoverDelay)
    guard wanted else { return }
    let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
    // Global monitors see events headed for other apps; the local one covers Bareto's own windows.
    if let global = NSEvent.addGlobalMonitorForEvents(
      matching: mask,
      handler: { [weak self] _ in
        MainActor.assumeIsolated { self?.pointerMoved() }
      })
    {
      monitors.append(global)
    }
    if let local = NSEvent.addLocalMonitorForEvents(
      matching: mask,
      handler: { [weak self] event in
        MainActor.assumeIsolated { self?.pointerMoved() }
        return event
      })
    {
      monitors.append(local)
    }
  }

  private func pointerMoved() {
    perform(tracker.handle(.moved(BarScreens.pointerLocation), screens: screens()))
  }

  private func perform(_ actions: [PointerHoverAction]) {
    for action in actions {
      switch action {
      case .open: onOpen()
      case .startHoverTimer(let delay):
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
          Task { @MainActor in
            guard let self else { return }
            self.perform(self.tracker.handle(.hoverTimerFired, screens: self.screens()))
          }
        }
      case .cancelHoverTimer: timer?.invalidate()
      }
    }
  }
}
