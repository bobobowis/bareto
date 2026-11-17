import Foundation

public struct RevealState: Equatable, Sendable, Codable {
  public var hiddenShown: Bool
  public var alwaysHiddenShown: Bool

  public init(hiddenShown: Bool = false, alwaysHiddenShown: Bool = false) {
    self.hiddenShown = hiddenShown
    self.alwaysHiddenShown = alwaysHiddenShown
  }

  public static let collapsed = RevealState()
  public var isAnythingShown: Bool { hiddenShown || alwaysHiddenShown }
}

public enum RevealEvent: Equatable, Sendable {
  case toggleHidden
  case showHidden
  case toggleAlwaysHidden
  case hideAll
  case rehideTimerFired
  /// The pointer is over the bar, or one of the revealed items has its menu open.
  case interactionBegan
  case interactionEnded
  case settingsChanged(autoRehide: Bool, delay: TimeInterval)
}

public enum RevealEffect: Equatable, Sendable {
  case apply(RevealState)
  case scheduleRehide(after: TimeInterval)
  case cancelRehide
}

/// Decides what is revealed and when it hides again. Pure: timers and status items live outside.
public struct RevealMachine: Sendable {
  public private(set) var state: RevealState
  public private(set) var isInteracting = false
  public private(set) var autoRehide: Bool
  public private(set) var delay: TimeInterval

  public init(state: RevealState = .collapsed, autoRehide: Bool = true, delay: TimeInterval = 10) {
    self.state = state
    self.autoRehide = autoRehide
    self.delay = delay
  }

  public mutating func handle(_ event: RevealEvent) -> [RevealEffect] {
    switch event {
    case .toggleHidden:
      return transition(to: state.isAnythingShown ? .collapsed : RevealState(hiddenShown: true))
    case .showHidden:
      return transition(to: RevealState(hiddenShown: true, alwaysHiddenShown: state.alwaysHiddenShown))
    case .toggleAlwaysHidden:
      // The always-hidden section sits left of the hidden one, so it can only show alongside it.
      let target =
        state.alwaysHiddenShown
        ? RevealState(hiddenShown: true)
        : RevealState(hiddenShown: true, alwaysHiddenShown: true)
      return transition(to: target)
    case .hideAll:
      return transition(to: .collapsed)
    case .rehideTimerFired:
      guard !isInteracting, state.isAnythingShown else { return [] }
      return transition(to: .collapsed)
    case .interactionBegan:
      isInteracting = true
      return state.isAnythingShown ? [.cancelRehide] : []
    case .interactionEnded:
      isInteracting = false
      return rehideEffects()
    case .settingsChanged(let autoRehide, let delay):
      self.autoRehide = autoRehide
      self.delay = delay
      guard state.isAnythingShown else { return [] }
      return autoRehide ? rehideEffects() : [.cancelRehide]
    }
  }

  private mutating func transition(to target: RevealState) -> [RevealEffect] {
    var effects: [RevealEffect] = []
    if target != state {
      state = target
      effects.append(.apply(target))
    }
    if target.isAnythingShown {
      effects.append(contentsOf: rehideEffects())
    } else {
      effects.append(.cancelRehide)
    }
    return effects
  }

  private func rehideEffects() -> [RevealEffect] {
    guard state.isAnythingShown, autoRehide, !isInteracting else { return [] }
    return [.scheduleRehide(after: delay)]
  }
}
