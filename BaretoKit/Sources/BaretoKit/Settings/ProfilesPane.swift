import KeyboardShortcuts
import SwiftUI

struct ProfilesPane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var automation: AutomationCoordinator
  @EnvironmentObject private var hotkeys: HotkeyCenter
  @State private var selection: UUID?

  private var selectedIndex: Int? {
    model.config.profiles.firstIndex { $0.id == (selection ?? model.config.activeProfileID) }
  }

  var body: some View {
    HSplitView {
      VStack(spacing: 0) {
        List(selection: $selection) {
          ForEach(model.config.profiles) { profile in
            HStack {
              Text(profile.name)
              Spacer()
              if profile.id == automation.effectiveProfileID ?? model.config.activeProfileID {
                Image(systemName: "checkmark.circle.fill")
                  .foregroundStyle(.tint)
                  .accessibilityLabel("In use")
              }
            }
            .tag(profile.id)
          }
        }
        Divider()
        HStack {
          Button("New", systemImage: "plus") { add(copyOf: nil) }
          Button("Duplicate", systemImage: "plus.square.on.square") {
            if let index = selectedIndex { add(copyOf: model.config.profiles[index]) }
          }
          Button("Delete", systemImage: "minus") { deleteSelected() }
            .disabled(model.config.profiles.count < 2)
          Spacer()
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(8)
      }
      .frame(minWidth: 180, idealWidth: 200, maxWidth: 260)

      if let index = selectedIndex {
        detail(index: index)
      } else {
        Text("Select a profile").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .onAppear { selection = selection ?? model.config.activeProfileID }
  }

  private func detail(index: Int) -> some View {
    let profile = model.config.profiles[index]
    let signature = DisplaySignature(DisplayFactSource.current())
    let isPaired = model.config.profilePairings.contains { $0.signature == signature && $0.profileID == profile.id }
    return Form {
      Section {
        TextField("Name", text: $model.config.profiles[index].name)
      }
      Section("Use") {
        HStack {
          Button("Switch to This Profile") { activate(profile) }
            .disabled(profile.id == model.config.activeProfileID)
        }
        KeyboardShortcuts.Recorder("Hotkey", name: .profile(profile.id))
          .onAppear { hotkeys.registerProfile(profile.id) }
      }
      Section("Displays") {
        Toggle(
          "Switch to this profile whenever this display setup is connected",
          isOn: Binding(
            get: { isPaired },
            set: { paired in
              model.config.profilePairings.removeAll { $0.signature == signature }
              if paired {
                model.config.profilePairings.append(ProfilePairing(signature: signature, profileID: profile.id))
              }
            }
          )
        )
        LabeledContent("Current setup", value: signature.summary)
      }
    }
    .formStyle(.grouped)
  }

  private func add(copyOf source: Profile?) {
    let name = source.map { "\($0.name) Copy" } ?? "Profile \(model.config.profiles.count + 1)"
    var profile = source ?? Profile(name: name)
    profile.id = UUID()
    profile.name = name
    model.config.profiles.append(profile)
    selection = profile.id
  }

  private func deleteSelected() {
    guard let index = selectedIndex, model.config.profiles.count > 1 else { return }
    let removed = model.config.profiles.remove(at: index)
    model.config.profilePairings.removeAll { $0.profileID == removed.id }
    KeyboardShortcuts.reset(.profile(removed.id))
    if model.config.activeProfileID == removed.id {
      model.config.activeProfileID = model.config.profiles[0].id
    }
    selection = model.config.activeProfileID
  }

  private func activate(_ profile: Profile) {
    model.config.activeProfileID = profile.id
  }
}
