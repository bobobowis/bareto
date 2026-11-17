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

  public init(dividers: any SectionDividing, timer: any RehideTiming, settings: GeneralSettings) {
    self.dividers = dividers
    self.timer = timer
    machine = RevealMachine(autoRehide: settings.autoRehide, delay: settings.autoRehideDelay)
    state = machine.state
    dividers.apply(machine.state)
  }

  public func send(_ event: RevealEvent) {
    for effect in machine.handle(event) {
      switch effect {
      case .apply(let newState):
        state = newState
        dividers.apply(newState)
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
