import Foundation
import Testing

@testable import BaretoKit

@MainActor
@Suite struct AutomationCoordinatorTests {
  private let focus = Profile(name: "Focus")

  private func make(_ configure: (inout AppConfig) -> Void) -> (AutomationCoordinator, AppModel, FakeFacts) {
    var config = AppConfig()
    config.profiles.append(focus)
    configure(&config)
    let model = AppModel(
      environment: AppEnvironment(
        configStore: InMemoryConfigStore(config), permissions: FakePermissions(), loginItem: FakeLoginItem())
    )
    let facts = FakeFacts()
    return (AutomationCoordinator(model: model, facts: facts, debounce: .zero), model, facts)
  }

  private var onBattery: Trigger {
    Trigger(name: "Battery", conditions: [.battery(.onBattery)], actions: [.profile(focus.id)])
  }

  @Test func withoutTriggersTheSelectedProfileIsInForce() {
    let (coordinator, model, _) = make { _ in }
    coordinator.evaluateNow()
    #expect(coordinator.effectiveProfileID == model.config.activeProfileID)
    #expect(coordinator.activeTriggers.isEmpty)
  }

  @Test func aTriggerPutsItsProfileInForceAndRevertsWithoutChangingTheSelection() {
    let trigger = onBattery
    let (coordinator, model, facts) = make { $0.triggers = [trigger] }
    coordinator.evaluateNow()
    facts.facts.onBattery = true
    coordinator.evaluateNow()
    #expect(coordinator.effectiveProfileID == focus.id)
    #expect(coordinator.activeTriggers == [trigger.id])
    #expect(model.config.activeProfileID == AppConfig.defaultProfileID)
    facts.facts.onBattery = false
    coordinator.evaluateNow()
    #expect(coordinator.effectiveProfileID == AppConfig.defaultProfileID)
    #expect(coordinator.activeTriggers.isEmpty)
  }

  @Test func onlyTheNeededConditionsAreWatched() {
    let (coordinator, _, facts) = make {
      $0.triggers = [onBattery, Trigger(name: "Off", enabled: false, conditions: [.cameraInUse])]
    }
    coordinator.start()
    #expect(facts.watched == [.battery(.onBattery)])
  }

  @Test func aFactChangeLeadsToAnEvaluation() async throws {
    let (coordinator, _, facts) = make { $0.triggers = [onBattery] }
    coordinator.start()
    facts.change { $0.onBattery = true }
    // The evaluation is debounced onto a later turn of the main actor; wait for it to land.
    for _ in 0..<200 where coordinator.effectiveProfileID != focus.id {
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(coordinator.effectiveProfileID == focus.id)
  }

  @Test func aOneShotTriggerChangesTheSavedSetup() {
    let (coordinator, model, facts) = make {
      $0.triggers = [
        Trigger(name: "Go", conditions: [.focus], actions: [.profile(focus.id)], revertOnExit: false)
      ]
    }
    facts.facts.focusOn = true
    coordinator.evaluateNow()
    #expect(model.config.activeProfileID == focus.id)
    facts.facts.focusOn = false
    coordinator.evaluateNow()
    #expect(model.config.activeProfileID == focus.id)
    #expect(coordinator.effectiveProfileID == focus.id)
  }
}

@MainActor
@Suite struct FactsMonitorTests {
  final class CountingSource: FactSource {
    var starts = 0
    var stops = 0
    var lastConditions: [Condition] = []

    func start(watching conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
      starts += 1
      lastConditions = conditions
    }

    func stop() { stops += 1 }

    func fill(_ facts: inout SystemFacts) { facts.focusOn = true }
  }

  @Test func sourcesStartAndStopWithTheConditionsThatNeedThem() {
    let battery = CountingSource()
    let camera = CountingSource()
    let displays = CountingSource()
    let monitor = FactsMonitor(sources: [.battery: battery, .camera: camera, .displays: displays])
    monitor.watch([.battery(.onBattery)]) {}
    #expect(battery.starts == 1)
    #expect(camera.starts == 0)
    #expect(displays.starts == 1)
    #expect(battery.lastConditions == [.battery(.onBattery)])
    monitor.watch([.cameraInUse]) {}
    #expect(battery.stops == 1)
    #expect(camera.starts == 1)
    #expect(monitor.runningKinds == [.camera, .displays])
  }

  @Test func onlyRunningSourcesContributeFacts() {
    let focus = CountingSource()
    let monitor = FactsMonitor(sources: [.focus: focus])
    #expect(!monitor.current().focusOn)
    monitor.watch([.focus]) {}
    #expect(monitor.current().focusOn)
  }

  @Test func everyConditionMapsToASourceInTheLiveMonitor() {
    let monitor = FactsMonitor.live(focus: FocusFactSource())
    let conditions: [Condition] = [
      .battery(.onBattery), .wifi(.connected(ssid: "x")), .app(bundleID: "x", frontmostOnly: false),
      .microphoneInUse, .cameraInUse, .focus, .schedule(Schedule()), .displays(.externalConnected),
      .script(ScriptCondition(command: "true", interval: 3600)),
    ]
    monitor.watch(conditions) {}
    #expect(monitor.runningKinds == Set(conditions.map(\.factKind)))
    let facts = monitor.current()
    #expect(!facts.displays.isEmpty)
    #expect((1...7).contains(facts.weekday))
    monitor.watch([]) {}
    #expect(monitor.runningKinds == [.displays])
  }
}

@Suite struct ScriptRunnerTests {
  @Test func exitCodeAndOutputAreCaptured() async {
    let ok = await ScriptRunner.run("printf 'hello\\n'")
    #expect(ok == ScriptResult(exitCode: 0, output: "hello", timedOut: false))
    let failed = await ScriptRunner.run("exit 3")
    #expect(failed.exitCode == 3)
  }

  @Test func aHungScriptIsStopped() async {
    let start = Date()
    let result = await ScriptRunner.run("sleep 30", timeout: 0.3)
    #expect(result.timedOut)
    #expect(result.exitCode == 124)
    #expect(Date().timeIntervalSince(start) < 5)
  }

  @Test func aMissingShellIsReportedNotThrown() async {
    let result = await ScriptRunner.run("true", shell: "/no/such/shell")
    #expect(result.exitCode == 127)
  }

  @Test func largeOutputDoesNotDeadlockAndIsCapped() async {
    let result = await ScriptRunner.run("head -c 300000 /dev/zero | tr '\\0' 'a'")
    #expect(result.exitCode == 0)
    #expect(result.output.count == 64 * 1024)
  }
}

@Suite struct ScheduleSourceTests {
  @Test func weekdayAndMinuteComeFromTheCalendar() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    // 2026-11-17 is a Tuesday.
    let date = calendar.date(from: DateComponents(year: 2026, month: 11, day: 17, hour: 22, minute: 41))!
    let (weekday, minute) = ScheduleFactSource.weekdayAndMinute(date, calendar: calendar)
    #expect(weekday == 3)
    #expect(minute == 22 * 60 + 41)
  }
}
