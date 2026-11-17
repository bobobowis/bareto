import KeyboardShortcuts
import SwiftUI

struct GeneralPane: View {
  @EnvironmentObject private var model: AppModel

  var body: some View {
    Form {
      Section("Startup") {
        Toggle(
          "Launch Bareto at login",
          isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) })
        )
      }
      Section("Revealing hidden items") {
        Toggle("Click the Bareto icon to show or hide", isOn: $model.config.general.revealOnClick)
        KeyboardShortcuts.Recorder("Show or hide hidden items", name: .toggleHidden)
        KeyboardShortcuts.Recorder("Show or hide always-hidden items", name: .toggleAlwaysHidden)
        Toggle("Show when the pointer rests in the menu bar", isOn: $model.config.general.revealOnHover)
        Toggle("Show when I scroll or swipe in the menu bar", isOn: $model.config.general.revealOnScroll)
        Toggle("Hide again automatically", isOn: $model.config.general.autoRehide)
        if model.config.general.autoRehide {
          LabeledContent("Hide after") {
            HStack {
              Slider(value: $model.config.general.autoRehideDelay, in: 2...60, step: 1)
                .frame(width: 180)
                .accessibilityLabel("Seconds before hiding again")
              Text("\(Int(model.config.general.autoRehideDelay)) s")
                .monospacedDigit()
                .frame(width: 36, alignment: .trailing)
            }
          }
        }
      }
      Section("New items") {
        Picker("Items that appear for the first time go to", selection: $model.config.general.newItemPlacement) {
          Text("Shown").tag(MenuBarSection.shown)
          Text("Hidden").tag(MenuBarSection.hidden)
        }
      }
      Section("Permissions") {
        ForEach(Permission.allCases) { permission in
          PermissionRow(permission: permission)
        }
      }
    }
    .formStyle(.grouped)
    .onAppear { model.beginWatchingPermissions() }
    .onDisappear { model.endWatchingPermissions() }
  }
}

struct PermissionRow: View {
  @EnvironmentObject private var model: AppModel
  let permission: Permission

  private var isGranted: Bool { model.grantedPermissions.contains(permission) }

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: permission.symbolName)
        .font(.title2)
        .frame(width: 30)
        .foregroundStyle(.secondary)
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 6) {
          Text(permission.title).font(.headline)
          Text(permission.isRequired ? "Required" : "Optional")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Text(permission.rationale)
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 12)
      if isGranted {
        Label("Granted", systemImage: "checkmark.circle.fill")
          .foregroundStyle(.green)
          .accessibilityLabel("\(permission.title) granted")
      } else {
        Button("Grant…") { model.grant(permission) }
          .accessibilityLabel("Grant \(permission.title)")
      }
    }
    .padding(.vertical, 4)
  }
}
