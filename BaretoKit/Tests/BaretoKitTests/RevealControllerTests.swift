import Testing

@testable import BaretoKit

@MainActor
@Suite struct RevealControllerTests {
  private func make(
    settings: GeneralSettings = GeneralSettings(autoRehide: true, autoRehideDelay: 5)
  ) -> (RevealController, FakeSectionDividers, ManualRehideTimer) {
    let dividers = FakeSectionDividers()
    let timer = ManualRehideTimer()
    return (RevealController(dividers: dividers, timer: timer, settings: settings), dividers, timer)
  }

  @Test func startsCollapsedAndAppliesIt() {
    let (controller, dividers, timer) = make()
    #expect(controller.state == .collapsed)
    #expect(dividers.applied == [.collapsed])
    #expect(timer.pendingDelay == nil)
  }

  @Test func theBarCanBeLeftUntouchedUntilAsked() {
    let dividers = FakeSectionDividers()
    let controller = RevealController(
      dividers: dividers,
      timer: ManualRehideTimer(),
      settings: GeneralSettings(),
      applyInitialState: false
    )
    #expect(dividers.applied.isEmpty)
    controller.applyCurrentState()
    #expect(dividers.applied == [.collapsed])
  }

  @Test func hidingWaitsForPreparationWhenThereIsSome() async {
    let (controller, dividers, _) = make()
    controller.send(.showHidden)
    var prepared = false
    controller.prepareToHide = { { prepared = true } }
    controller.send(.hideAll)
    #expect(controller.state == .collapsed)
    #expect(dividers.applied.last == RevealState(hiddenShown: true))
    for _ in 0..<200 where dividers.applied.last != .collapsed { await Task.yield() }
    #expect(prepared)
    #expect(dividers.applied.last == .collapsed)
  }

  @Test func hidingIsImmediateWithoutPreparation() {
    let (controller, dividers, _) = make()
    controller.send(.showHidden)
    controller.prepareToHide = { nil }
    controller.send(.hideAll)
    #expect(dividers.applied.last == .collapsed)
  }

  @Test func revealingNeverWaits() {
    let (controller, dividers, _) = make()
    controller.prepareToHide = { {} }
    controller.send(.showHidden)
    #expect(dividers.applied.last == RevealState(hiddenShown: true))
  }

  @Test func toggleRevealsAndArmsTheTimer() {
    let (controller, dividers, timer) = make()
    controller.send(.toggleHidden)
    #expect(controller.state.hiddenShown)
    #expect(dividers.applied.last == RevealState(hiddenShown: true))
    #expect(timer.pendingDelay == 5)
  }

  @Test func timerFiringHidesAgain() {
    let (controller, dividers, timer) = make()
    controller.send(.toggleHidden)
    timer.fire()
    #expect(controller.state == .collapsed)
    #expect(dividers.applied.last == .collapsed)
    #expect(timer.pendingDelay == nil)
  }

  @Test func interactionHoldsTheRevealOpen() {
    let (controller, _, timer) = make()
    controller.send(.toggleHidden)
    controller.send(.interactionBegan)
    #expect(timer.pendingDelay == nil)
    controller.send(.interactionEnded)
    #expect(timer.pendingDelay == 5)
  }

  @Test func settingsUpdateChangesTheDelay() {
    let (controller, _, timer) = make()
    controller.send(.toggleHidden)
    controller.update(settings: GeneralSettings(autoRehide: true, autoRehideDelay: 2))
    #expect(timer.pendingDelay == 2)
    controller.update(settings: GeneralSettings(autoRehide: false))
    #expect(timer.pendingDelay == nil)
    #expect(controller.state.hiddenShown)
  }

  @Test func stateChangesAreReported() {
    let (controller, _, _) = make()
    var seen: [RevealState] = []
    controller.onStateChange = { seen.append($0) }
    controller.send(.toggleAlwaysHidden)
    controller.send(.hideAll)
    #expect(seen == [RevealState(hiddenShown: true, alwaysHiddenShown: true), .collapsed])
  }
}
