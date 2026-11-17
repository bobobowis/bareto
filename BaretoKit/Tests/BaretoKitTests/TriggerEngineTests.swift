import Foundation
import Testing

@testable import BaretoKit

private func id(_ key: String) -> MenuItemID { MenuItemID(bundleID: "com.example", key: key) }

private func facts(_ configure: (inout SystemFacts) -> Void) -> SystemFacts {
  var facts = SystemFacts()
  configure(&facts)
  return facts
}

private let laptop = DisplayDescriptor(width: 1512, height: 982, isBuiltIn: true)
private let monitor = DisplayDescriptor(width: 2560, height: 1440, isBuiltIn: false)

@Suite struct ConditionTests {
  @Test func batteryConditions() {
    let unplugged = facts {
      $0.onBattery = true
      $0.batteryPercent = 18
    }
    #expect(Condition.battery(.onBattery).isSatisfied(by: unplugged))
    #expect(!Condition.battery(.charging).isSatisfied(by: unplugged))
    #expect(Condition.battery(.below(percent: 20)).isSatisfied(by: unplugged))
    #expect(!Condition.battery(.below(percent: 18)).isSatisfied(by: unplugged))
    #expect(!Condition.battery(.below(percent: 20)).isSatisfied(by: SystemFacts()))
  }

  @Test func wifiConditions() {
    let cafe = facts { $0.ssid = "Cafe Guest" }
    #expect(Condition.wifi(.connected(ssid: "Cafe Guest")).isSatisfied(by: cafe))
    #expect(Condition.wifi(.notConnected(ssid: "Home")).isSatisfied(by: cafe))
    #expect(Condition.wifi(.untrusted(trusted: ["Home", "Office"])).isSatisfied(by: cafe))
    #expect(!Condition.wifi(.untrusted(trusted: ["Cafe Guest"])).isSatisfied(by: cafe))
  }

  @Test func anUnreadableNetworkNameIsNeverTreatedAsUntrusted() {
    // Without Location permission the name is nil; guessing "public" would fire VPN triggers at home.
    #expect(!Condition.wifi(.untrusted(trusted: ["Home"])).isSatisfied(by: SystemFacts()))
    #expect(Condition.wifi(.notConnected(ssid: "Home")).isSatisfied(by: SystemFacts()))
  }

  @Test func appConditions() {
    let meeting = facts {
      $0.runningApps = ["us.zoom.xos", "com.apple.Safari"]
      $0.frontmostApp = "com.apple.Safari"
    }
    #expect(Condition.app(bundleID: "us.zoom.xos", frontmostOnly: false).isSatisfied(by: meeting))
    #expect(!Condition.app(bundleID: "us.zoom.xos", frontmostOnly: true).isSatisfied(by: meeting))
    #expect(Condition.app(bundleID: "com.apple.Safari", frontmostOnly: true).isSatisfied(by: meeting))
  }

  @Test func deviceAndFocusConditions() {
    let call = facts {
      $0.microphoneInUse = true
      $0.focusOn = true
    }
    #expect(Condition.microphoneInUse.isSatisfied(by: call))
    #expect(!Condition.cameraInUse.isSatisfied(by: call))
    #expect(Condition.focus.isSatisfied(by: call))
  }

  @Test func scheduleWithinOneDay() {
    let workHours = Schedule(weekdays: Set(2...6), startMinute: 9 * 60, endMinute: 18 * 60)
    #expect(workHours.contains(weekday: 2, minute: 9 * 60))
    #expect(workHours.contains(weekday: 6, minute: 17 * 60 + 59))
    #expect(!workHours.contains(weekday: 6, minute: 18 * 60))
    #expect(!workHours.contains(weekday: 1, minute: 12 * 60))
  }

  @Test func scheduleAcrossMidnightBelongsToTheDayItStarted() {
    let night = Schedule(weekdays: [6], startMinute: 22 * 60, endMinute: 2 * 60)
    #expect(night.contains(weekday: 6, minute: 23 * 60))
    #expect(night.contains(weekday: 7, minute: 60))
    #expect(!night.contains(weekday: 7, minute: 23 * 60))
    #expect(!night.contains(weekday: 6, minute: 60))
    #expect(Schedule(weekdays: [7], startMinute: 23 * 60, endMinute: 60).contains(weekday: 1, minute: 30))
  }

  @Test func nextScheduleBoundary() {
    let schedule = Schedule(startMinute: 9 * 60, endMinute: 18 * 60)
    #expect(schedule.minutesUntilNextBoundary(from: 8 * 60) == 60)
    #expect(schedule.minutesUntilNextBoundary(from: 9 * 60) == 9 * 60)
    #expect(schedule.minutesUntilNextBoundary(from: 20 * 60) == 13 * 60)
  }

  @Test func displayConditions() {
    let docked = facts { $0.displays = [monitor, laptop] }
    let mobile = facts { $0.displays = [laptop] }
    #expect(Condition.displays(.externalConnected).isSatisfied(by: docked))
    #expect(!Condition.displays(.externalConnected).isSatisfied(by: mobile))
    #expect(Condition.displays(.builtInOnly).isSatisfied(by: mobile))
    #expect(!Condition.displays(.builtInOnly).isSatisfied(by: SystemFacts()))
    #expect(Condition.displays(.matches(DisplaySignature([laptop, monitor]))).isSatisfied(by: docked))
  }

  @Test func displaySignatureIgnoresOrder() {
    #expect(DisplaySignature([monitor, laptop]) == DisplaySignature([laptop, monitor]))
    #expect(DisplaySignature([monitor, laptop]).summary == "Built-in + 2560×1440")
  }

  @Test func scriptAndLocationConditions() {
    let script = ScriptCondition(command: "test -f /tmp/flag")
    let place = LocationCondition(name: "Office", latitude: 41.39, longitude: 2.16)
    let now = facts {
      $0.passingScripts = [script.command]
      $0.regionsInside = [place.regionID]
    }
    #expect(Condition.script(script).isSatisfied(by: now))
    #expect(Condition.location(place).isSatisfied(by: now))
    #expect(!Condition.script(script).isSatisfied(by: SystemFacts()))
  }

  @Test func triggerMatchModes() {
    let conditions: [Condition] = [.battery(.onBattery), .microphoneInUse]
    let onlyBattery = facts { $0.onBattery = true }
    #expect(!Trigger(name: "all", match: .all, conditions: conditions).isActive(for: onlyBattery))
    #expect(Trigger(name: "any", match: .any, conditions: conditions).isActive(for: onlyBattery))
    #expect(!Trigger(name: "off", enabled: false, match: .any, conditions: conditions).isActive(for: onlyBattery))
    #expect(!Trigger(name: "empty", conditions: []).isActive(for: onlyBattery))
  }

  @Test func triggersSurviveEncoding() throws {
    let trigger = Trigger(
      name: "Everything",
      match: .any,
      conditions: [
        .battery(.below(percent: 20)), .wifi(.untrusted(trusted: ["Home"])),
        .app(bundleID: "us.zoom.xos", frontmostOnly: false), .microphoneInUse, .cameraInUse, .focus,
        .schedule(Schedule()), .displays(.matches(DisplaySignature([laptop]))),
        .script(ScriptCondition(command: "true")), .location(LocationCondition(name: "A", latitude: 1, longitude: 2)),
      ],
      actions: [.show([id("vpn")]), .hide([id("clock")]), .profile(UUID())],
      revertOnExit: false
    )
    let decoded = try JSONDecoder().decode(Trigger.self, from: JSONEncoder().encode(trigger))
    #expect(decoded == trigger)
  }
}

@Suite struct TriggerEngineTests {
  private let working = Profile(
    name: "Working", layout: BarLayout(shown: [id("clock")], hidden: [id("vpn"), id("battery")]))
  private let focus = Profile(
    name: "Focus", layout: BarLayout(shown: [], hidden: [id("clock"), id("vpn"), id("battery")]))
  private var profiles: [Profile] { [working, focus] }

  private func run(
    _ engine: inout TriggerEngine,
    triggers: [Trigger],
    facts: SystemFacts,
    selected: UUID? = nil,
    pairings: [ProfilePairing] = []
  ) -> (state: DesiredBarState, permanent: [PermanentChange]) {
    engine.evaluate(
      profiles: profiles,
      selectedProfileID: selected ?? working.id,
      pairings: pairings,
      triggers: triggers,
      facts: facts
    )
  }

  @Test func withoutTriggersTheSelectedProfileApplies() {
    var engine = TriggerEngine()
    let result = run(&engine, triggers: [], facts: SystemFacts())
    #expect(result.state.profileID == working.id)
    #expect(result.state.layout == working.layout)
    #expect(result.permanent.isEmpty)
  }

  @Test func showBatteryWhenUnplugged() {
    var engine = TriggerEngine()
    let trigger = Trigger(name: "Battery", conditions: [.battery(.onBattery)], actions: [.show([id("battery")])])
    let unplugged = run(&engine, triggers: [trigger], facts: facts { $0.onBattery = true })
    #expect(unplugged.state.layout.shown == [id("battery"), id("clock")])
    #expect(unplugged.state.layout.hidden == [id("vpn")])
    #expect(unplugged.state.activeTriggers == [trigger.id])
    let pluggedIn = run(&engine, triggers: [trigger], facts: SystemFacts())
    #expect(pluggedIn.state.layout == working.layout)
  }

  @Test func showVPNOnPublicWiFiAndMicInMeetings() {
    var engine = TriggerEngine()
    let vpn = Trigger(name: "VPN", conditions: [.wifi(.untrusted(trusted: ["Home"]))], actions: [.show([id("vpn")])])
    let hideClock = Trigger(name: "Meeting", conditions: [.microphoneInUse], actions: [.hide([id("clock")])])
    let result = run(
      &engine,
      triggers: [vpn, hideClock],
      facts: facts {
        $0.ssid = "Airport"
        $0.microphoneInUse = true
      }
    )
    #expect(result.state.layout.shown == [id("vpn")])
    #expect(result.state.layout.hidden == [id("battery"), id("clock")])
  }

  @Test func aProfileTriggerSwitchesAndReverts() {
    var engine = TriggerEngine()
    let trigger = Trigger(name: "Focus", conditions: [.focus], actions: [.profile(focus.id)])
    let on = run(&engine, triggers: [trigger], facts: facts { $0.focusOn = true })
    #expect(on.state.profileID == focus.id)
    #expect(on.state.layout == focus.layout)
    #expect(on.permanent.isEmpty)
    let off = run(&engine, triggers: [trigger], facts: SystemFacts())
    #expect(off.state.profileID == working.id)
  }

  @Test func laterTriggersWinOverEarlierOnes() {
    var engine = TriggerEngine()
    let show = Trigger(name: "Show", conditions: [.focus], actions: [.show([id("vpn")])])
    let hide = Trigger(name: "Hide", conditions: [.focus], actions: [.hide([id("vpn")])])
    let now = facts { $0.focusOn = true }
    #expect(run(&engine, triggers: [show, hide], facts: now).state.layout.hidden.contains(id("vpn")))
    #expect(run(&engine, triggers: [hide, show], facts: now).state.layout.shown.contains(id("vpn")))
  }

  @Test func aDisplayPairingAppliesItsProfileAndTriggersStillLayerOnTop() {
    var engine = TriggerEngine()
    let pairing = ProfilePairing(signature: DisplaySignature([laptop, monitor]), profileID: focus.id)
    let docked = facts { $0.displays = [laptop, monitor] }
    let paired = run(&engine, triggers: [], facts: docked, pairings: [pairing])
    #expect(paired.state.profileID == focus.id)
    let trigger = Trigger(
      name: "Battery", conditions: [.displays(.externalConnected)], actions: [.show([id("battery")])])
    let layered = run(&engine, triggers: [trigger], facts: docked, pairings: [pairing])
    #expect(layered.state.layout.shown == [id("battery")])
    let undocked = run(&engine, triggers: [trigger], facts: facts { $0.displays = [laptop] }, pairings: [pairing])
    #expect(undocked.state.profileID == working.id)
  }

  @Test func aOneShotTriggerFiresOnceOnEnteringAndIsReportedAsPermanent() {
    var engine = TriggerEngine()
    let trigger = Trigger(
      name: "Evening",
      conditions: [.schedule(Schedule(weekdays: [2], startMinute: 1080, endMinute: 1320))],
      actions: [.profile(focus.id), .hide([id("clock")])],
      revertOnExit: false
    )
    let evening = facts {
      $0.weekday = 2
      $0.minuteOfDay = 1100
    }
    let entered = run(&engine, triggers: [trigger], facts: evening)
    #expect(entered.permanent == [.selectProfile(focus.id), .moveItems([id("clock")], to: .hidden)])
    #expect(entered.state.profileID == focus.id)
    let stillInside = run(&engine, triggers: [trigger], facts: evening, selected: focus.id)
    #expect(stillInside.permanent.isEmpty)
    let left = run(&engine, triggers: [trigger], facts: SystemFacts(), selected: focus.id)
    #expect(left.permanent.isEmpty)
    #expect(left.state.profileID == focus.id)
    let again = run(&engine, triggers: [trigger], facts: evening, selected: working.id)
    #expect(again.permanent.count == 2)
  }

  @Test func unknownProfilesInActionsAreIgnored() {
    var engine = TriggerEngine()
    let trigger = Trigger(name: "Ghost", conditions: [.focus], actions: [.profile(UUID())])
    let result = run(&engine, triggers: [trigger], facts: facts { $0.focusOn = true })
    #expect(result.state.profileID == working.id)
  }

  @Test func watchedConditionsComeFromEnabledTriggersOnly() {
    let triggers = [
      Trigger(name: "On", conditions: [.focus, .cameraInUse]),
      Trigger(name: "Off", enabled: false, conditions: [.microphoneInUse]),
    ]
    #expect(triggers.watchedConditions == [.focus, .cameraInUse])
  }
}
