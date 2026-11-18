import Combine
import Foundation

@MainActor
public protocol RehideTiming: AnyObject {
  func start(after delay: TimeInterval, handler: @escaping @MainActor () -> Void)
  func cancel()
}

public final class SystemRehideTimer: RehideTiming {
  private var timer: Timer?

  public init() {}

  public func start(after delay: TimeInterval, handler: @escaping @MainActor () -> Void) {
    timer?.invalidate()
    timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
      Task { @MainActor in handler() }
    }
  }

  public func cancel() {
    timer?.invalidate()
    timer = nil
  }
}

public final class ManualRehideTimer: RehideTiming {
  public private(set) var pendingDelay: TimeInterval?
  private var handler: (@MainActor () -> Void)?

  public init() {}

  public func start(after delay: TimeInterval, handler: @escaping @MainActor () -> Void) {
    pendingDelay = delay
    self.handler = handler
  }

  public func cancel() {
    pendingDelay = nil
    handler = nil
  }

  public func fire() {
    let pending = handler
    cancel()
    pending?()
  }
}

/// Connects the reveal state machine to the dividers and the rehide timer.
@MainActor
public final class RevealController: ObservableObject {
  @Published public private(set) var state: RevealState

  private var machine: RevealMachine
  private let dividers: any SectionDividing
  private let timer: any RehideTiming
  public var onStateChange: ((RevealState) -> Void)?
  /// Asked just before something is hidden. Returns work that must finish first (putting the
  /// boundary items back in order), or nil when hiding can go ahead at once.
  public var prepareToHide: (() -> (() async -> Void)?)?

  /// `applyInitialState: false` leaves the bar untouched until `applyCurrentState()`, so the
  /// items can be read once before anything is hidden.
  public init(
    dividers: any SectionDividing,
    timer: any RehideTiming,
    settings: GeneralSettings,
    applyInitialState: Bool = true
  ) {
    self.dividers = dividers
    self.timer = timer
    machine = RevealMachine(autoRehide: settings.autoRehide, delay: settings.autoRehideDelay)
    state = machine.state
    if applyInitialState { dividers.apply(machine.state) }
  }

  public func applyCurrentState() { dividers.apply(state) }

  public func setArranging(_ arranging: Bool) { dividers.setArranging(arranging) }

  public func send(_ event: RevealEvent) {
    for effect in machine.handle(event) {
      switch effect {
      case .apply(let newState):
        let hides =
          (state.hiddenShown && !newState.hiddenShown) || (state.alwaysHiddenShown && !newState.alwaysHiddenShown)
        state = newState
        if hides, let work = prepareToHide?() {
          Task { [weak self] in
            await work()
            guard let self, self.state == newState else { return }
            self.dividers.apply(newState)
          }
        } else {
          dividers.apply(newState)
        }
        onStateChange?(newState)
      case .scheduleRehide(let delay):
        timer.start(after: delay) { [weak self] in self?.send(.rehideTimerFired) }
      case .cancelRehide:
        timer.cancel()
      }
    }
  }

  public func update(settings: GeneralSettings) {
    send(.settingsChanged(autoRehide: settings.autoRehide, delay: settings.autoRehideDelay))
  }
}
