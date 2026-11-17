import AppKit
import SwiftUI

struct TriggersPane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var automation: AutomationCoordinator
  @State private var selection: UUID?

  private var selectedIndex: Int? { model.config.triggers.firstIndex { $0.id == selection } }

  var body: some View {
    HSplitView {
      VStack(spacing: 0) {
        List(selection: $selection) {
          ForEach(model.config.triggers) { trigger in
            HStack {
              Circle()
                .fill(automation.activeTriggers.contains(trigger.id) ? Color.green : Color.secondary.opacity(0.4))
                .frame(width: 8, height: 8)
                .accessibilityLabel(automation.activeTriggers.contains(trigger.id) ? "Active now" : "Not active")
              Text(trigger.name).foregroundStyle(trigger.enabled ? .primary : .secondary)
            }
            .tag(trigger.id)
          }
          .onMove { model.config.triggers.move(fromOffsets: $0, toOffset: $1) }
        }
        Divider()
        HStack {
          Menu("Add", systemImage: "plus") {
            ForEach(TriggerTemplate.allCases) { template in
              Button(template.title) { add(template.make()) }
            }
          }
          .menuStyle(.borderlessButton)
          .fixedSize()
          Button("Delete", systemImage: "minus") {
            if let index = selectedIndex {
              model.config.triggers.remove(at: index)
              selection = nil
            }
          }
          .disabled(selectedIndex == nil)
          Spacer()
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(8)
      }
      .frame(minWidth: 180, idealWidth: 210, maxWidth: 280)

      if let index = selectedIndex {
        TriggerEditor(trigger: $model.config.triggers[index])
      } else {
        VStack(spacing: 8) {
          Text("Triggers change the menu bar by themselves.").font(.headline)
          Text(
            "Show the battery when unplugged, the VPN on public Wi-Fi, the microphone during meetings. Add one with +. Triggers lower in the list win when two disagree."
          )
          .multilineTextAlignment(.center)
          .foregroundStyle(.secondary)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
  }

  private func add(_ trigger: Trigger) {
    model.config.triggers.append(trigger)
    selection = trigger.id
  }
}

/// Ready-made starting points, including the three examples every menu bar manager leads with.
enum TriggerTemplate: String, CaseIterable, Identifiable {
  case battery
  case publicWiFi
  case meeting
  case workHours
  case externalDisplay
  case empty

  var id: String { rawValue }

  var title: String {
    switch self {
    case .battery: "Show an item when on battery"
    case .publicWiFi: "Show an item on untrusted Wi-Fi"
    case .meeting: "Show an item while the microphone is in use"
    case .workHours: "Switch profile during work hours"
    case .externalDisplay: "Switch profile with an external display"
    case .empty: "Empty trigger"
    }
  }

  func make() -> Trigger {
    switch self {
    case .battery:
      Trigger(name: "On battery", conditions: [.battery(.onBattery)], actions: [.show([])])
    case .publicWiFi:
      Trigger(name: "Untrusted Wi-Fi", conditions: [.wifi(.untrusted(trusted: []))], actions: [.show([])])
    case .meeting:
      Trigger(name: "In a meeting", match: .any, conditions: [.microphoneInUse, .cameraInUse], actions: [.show([])])
    case .workHours:
      Trigger(name: "Work hours", conditions: [.schedule(Schedule())], actions: [.profile(AppConfig.defaultProfileID)])
    case .externalDisplay:
      Trigger(
        name: "External display",
        conditions: [.displays(.externalConnected)],
        actions: [.profile(AppConfig.defaultProfileID)]
      )
    case .empty:
      Trigger(name: "New trigger")
    }
  }
}

struct TriggerEditor: View {
  @Binding var trigger: Trigger

  var body: some View {
    Form {
      Section {
        TextField("Name", text: $trigger.name)
        Toggle("Enabled", isOn: $trigger.enabled)
      }
      Section("When") {
        if trigger.conditions.count > 1 {
          Picker("Match", selection: $trigger.match) {
            Text("All conditions").tag(TriggerMatch.all)
            Text("Any condition").tag(TriggerMatch.any)
          }
        }
        ForEach(trigger.conditions.indices, id: \.self) { index in
          HStack(alignment: .top) {
            ConditionEditor(condition: $trigger.conditions[index])
            Spacer()
            Button("Remove condition", systemImage: "minus.circle") { trigger.conditions.remove(at: index) }
              .labelStyle(.iconOnly)
              .buttonStyle(.borderless)
          }
        }
        Menu("Add Condition") {
          ForEach(ConditionKind.allCases) { kind in
            Button(kind.title) { trigger.conditions.append(kind.makeDefault()) }
          }
        }
        .fixedSize()
      }
      Section("Do") {
        ForEach(trigger.actions.indices, id: \.self) { index in
          HStack(alignment: .top) {
            ActionEditor(action: $trigger.actions[index])
            Spacer()
            Button("Remove action", systemImage: "minus.circle") { trigger.actions.remove(at: index) }
              .labelStyle(.iconOnly)
              .buttonStyle(.borderless)
          }
        }
        Menu("Add Action") {
          Button("Show items") { trigger.actions.append(.show([])) }
          Button("Hide items") { trigger.actions.append(.hide([])) }
          Button("Switch profile") { trigger.actions.append(.profile(AppConfig.defaultProfileID)) }
        }
        .fixedSize()
        Toggle("Undo when the conditions no longer hold", isOn: $trigger.revertOnExit)
      }
    }
    .formStyle(.grouped)
  }
}

enum ConditionKind: String, CaseIterable, Identifiable {
  case battery, wifi, app, microphone, camera, focus, schedule, displays, script, location

  var id: String { rawValue }

  var title: String {
    switch self {
    case .battery: "Battery"
    case .wifi: "Wi-Fi network"
    case .app: "App running"
    case .microphone: "Microphone in use"
    case .camera: "Camera in use"
    case .focus: "Focus is on"
    case .schedule: "Time of day"
    case .displays: "Displays"
    case .script: "Script succeeds"
    case .location: "Location"
    }
  }

  func makeDefault() -> Condition {
    switch self {
    case .battery: .battery(.onBattery)
    case .wifi: .wifi(.untrusted(trusted: []))
    case .app: .app(bundleID: "", frontmostOnly: false)
    case .microphone: .microphoneInUse
    case .camera: .cameraInUse
    case .focus: .focus
    case .schedule: .schedule(Schedule())
    case .displays: .displays(.externalConnected)
    case .script: .script(ScriptCondition(command: ""))
    case .location: .location(LocationCondition(name: "", latitude: 0, longitude: 0))
    }
  }
}

struct ConditionEditor: View {
  @Binding var condition: Condition

  var body: some View {
    switch condition {
    case .battery(let battery): batteryEditor(battery)
    case .wifi(let wifi): wifiEditor(wifi)
    case .app(let bundleID, let frontmostOnly): appEditor(bundleID, frontmostOnly)
    case .microphoneInUse: Label("Microphone in use", systemImage: "mic")
    case .cameraInUse: Label("Camera in use", systemImage: "video")
    case .focus:
      VStack(alignment: .leading) {
        Label("Focus is on", systemImage: "moon")
        Text(
          "macOS does not let apps read Focus. Add a Shortcuts automation that runs “Set Focus State” for Bareto when a Focus turns on or off."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      }
    case .schedule(let schedule): scheduleEditor(schedule)
    case .displays(let displays): displaysEditor(displays)
    case .script(let script): scriptEditor(script)
    case .location(let location): locationEditor(location)
    }
  }

  private func batteryEditor(_ battery: BatteryCondition) -> some View {
    let kind: Int
    var percent = 20
    switch battery {
    case .onBattery: kind = 0
    case .charging: kind = 1
    case .below(let value):
      kind = 2
      percent = value
    }
    return HStack {
      Picker(
        "Battery",
        selection: Binding(
          get: { kind },
          set: { condition = .battery($0 == 0 ? .onBattery : $0 == 1 ? .charging : .below(percent: percent)) })
      ) {
        Text("On battery power").tag(0)
        Text("Charging").tag(1)
        Text("Below a level").tag(2)
      }
      if kind == 2 {
        Stepper(
          "\(percent)%",
          value: Binding(get: { percent }, set: { condition = .battery(.below(percent: $0)) }),
          in: 5...95,
          step: 5
        )
      }
    }
  }

  private func wifiEditor(_ wifi: WiFiCondition) -> some View {
    let kind: Int
    let text: String
    switch wifi {
    case .connected(let ssid): (kind, text) = (0, ssid)
    case .notConnected(let ssid): (kind, text) = (1, ssid)
    case .untrusted(let trusted): (kind, text) = (2, trusted.joined(separator: ", "))
    }
    func make(_ kind: Int, _ text: String) -> Condition {
      switch kind {
      case 0: .wifi(.connected(ssid: text))
      case 1: .wifi(.notConnected(ssid: text))
      default:
        .wifi(
          .untrusted(
            trusted: text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }))
      }
    }
    return VStack(alignment: .leading) {
      Picker("Wi-Fi", selection: Binding(get: { kind }, set: { condition = make($0, text) })) {
        Text("Connected to").tag(0)
        Text("Not connected to").tag(1)
        Text("On a network I do not trust").tag(2)
      }
      TextField(
        kind == 2 ? "Trusted networks, separated by commas" : "Network name",
        text: Binding(get: { text }, set: { condition = make(kind, $0) })
      )
      Text("Reading the network name needs the Location permission; macOS asks the first time.")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
  }

  private func appEditor(_ bundleID: String, _ frontmostOnly: Bool) -> some View {
    VStack(alignment: .leading) {
      HStack {
        TextField(
          "App bundle identifier",
          text: Binding(get: { bundleID }, set: { condition = .app(bundleID: $0, frontmostOnly: frontmostOnly) })
        )
        Menu("Running Apps") {
          ForEach(runningApps(), id: \.bundleID) { app in
            Button(app.name) { condition = .app(bundleID: app.bundleID, frontmostOnly: frontmostOnly) }
          }
        }
        .fixedSize()
      }
      Toggle(
        "Only while it is the frontmost app",
        isOn: Binding(get: { frontmostOnly }, set: { condition = .app(bundleID: bundleID, frontmostOnly: $0) })
      )
    }
  }

  private func runningApps() -> [(name: String, bundleID: String)] {
    NSWorkspace.shared.runningApplications
      .filter { $0.activationPolicy == .regular }
      .compactMap { app in
        guard let bundleID = app.bundleIdentifier else { return nil }
        return (app.localizedName ?? bundleID, bundleID)
      }
      .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
  }

  private func scheduleEditor(_ schedule: Schedule) -> some View {
    func date(_ minute: Int) -> Date {
      Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
    }
    func minute(_ date: Date) -> Int {
      let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
      return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
    let symbols = Calendar.current.veryShortWeekdaySymbols
    return VStack(alignment: .leading) {
      HStack(spacing: 4) {
        ForEach(1...7, id: \.self) { weekday in
          Toggle(
            symbols[weekday - 1],
            isOn: Binding(
              get: { schedule.weekdays.contains(weekday) },
              set: { isOn in
                var updated = schedule
                if isOn { updated.weekdays.insert(weekday) } else { updated.weekdays.remove(weekday) }
                condition = .schedule(updated)
              }
            )
          )
          .toggleStyle(.button)
          .accessibilityLabel(Calendar.current.weekdaySymbols[weekday - 1])
        }
      }
      HStack {
        DatePicker(
          "From",
          selection: Binding(
            get: { date(schedule.startMinute) },
            set: {
              var updated = schedule
              updated.startMinute = minute($0)
              condition = .schedule(updated)
            }),
          displayedComponents: .hourAndMinute
        )
        DatePicker(
          "to",
          selection: Binding(
            get: { date(schedule.endMinute) },
            set: {
              var updated = schedule
              updated.endMinute = minute($0)
              condition = .schedule(updated)
            }),
          displayedComponents: .hourAndMinute
        )
      }
    }
  }

  private func displaysEditor(_ displays: DisplayCondition) -> some View {
    let current = DisplaySignature(DisplayFactSource.current())
    let kind: Int
    switch displays {
    case .externalConnected: kind = 0
    case .builtInOnly: kind = 1
    case .matches: kind = 2
    }
    return VStack(alignment: .leading) {
      Picker(
        "Displays",
        selection: Binding(
          get: { kind },
          set: { condition = .displays($0 == 0 ? .externalConnected : $0 == 1 ? .builtInOnly : .matches(current)) })
      ) {
        Text("An external display is connected").tag(0)
        Text("Only the built-in display").tag(1)
        Text("Exactly this setup").tag(2)
      }
      if case .matches(let signature) = displays {
        Text(signature.summary).font(.caption).foregroundStyle(.secondary)
      }
    }
  }

  private func scriptEditor(_ script: ScriptCondition) -> some View {
    VStack(alignment: .leading) {
      TextField(
        "Shell command; holds when it exits with status 0",
        text: Binding(
          get: { script.command }, set: { condition = .script(ScriptCondition(command: $0, interval: script.interval)) }
        )
      )
      .font(.body.monospaced())
      Stepper(
        "Run every \(Int(script.interval)) seconds",
        value: Binding(
          get: { script.interval }, set: { condition = .script(ScriptCondition(command: script.command, interval: $0)) }
        ),
        in: 5...3600,
        step: 5
      )
    }
  }

  private func locationEditor(_ location: LocationCondition) -> some View {
    func update(_ change: (inout LocationCondition) -> Void) {
      var updated = location
      change(&updated)
      condition = .location(updated)
    }
    return VStack(alignment: .leading) {
      TextField("Place name", text: Binding(get: { location.name }, set: { value in update { $0.name = value } }))
      HStack {
        TextField(
          "Latitude", value: Binding(get: { location.latitude }, set: { value in update { $0.latitude = value } }),
          format: .number.precision(.fractionLength(0...5)))
        TextField(
          "Longitude", value: Binding(get: { location.longitude }, set: { value in update { $0.longitude = value } }),
          format: .number.precision(.fractionLength(0...5)))
        TextField(
          "Radius (m)", value: Binding(get: { location.radius }, set: { value in update { $0.radius = value } }),
          format: .number.precision(.fractionLength(0)))
      }
    }
  }
}

struct ActionEditor: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var store: MenuBarItemStore
  @Binding var action: TriggerAction

  var body: some View {
    switch action {
    case .show(let ids):
      itemPicker(title: "Show", ids: ids) { action = .show($0) }
    case .hide(let ids):
      itemPicker(title: "Hide", ids: ids) { action = .hide($0) }
    case .profile(let id):
      Picker("Switch to profile", selection: Binding(get: { id }, set: { action = .profile($0) })) {
        ForEach(model.config.profiles) { profile in
          Text(profile.name).tag(profile.id)
        }
      }
    }
  }

  private func itemPicker(title: String, ids: [MenuItemID], update: @escaping ([MenuItemID]) -> Void) -> some View {
    let candidates = store.items.filter { $0.baretoKind == nil }
    let names = ids.map { id in candidates.first { $0.id == id }?.title ?? id.key }
    return VStack(alignment: .leading) {
      Menu("\(title): \(names.isEmpty ? "choose items" : names.joined(separator: ", "))") {
        if candidates.isEmpty {
          Text("No menu bar items found")
        }
        ForEach(candidates) { item in
          Toggle(
            item.title == item.ownerName ? item.title : "\(item.title) — \(item.ownerName)",
            isOn: Binding(
              get: { ids.contains(item.id) },
              set: { isOn in update(isOn ? ids + [item.id] : ids.filter { $0 != item.id }) }
            )
          )
        }
      }
      .fixedSize()
    }
  }
}
