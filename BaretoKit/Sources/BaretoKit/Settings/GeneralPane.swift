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
      Section("Bareto icon") {
        Picker("Clicking the Bareto icon opens", selection: $model.config.iconClickAction) {
          Text("Shelf").tag(IconClickAction.shelf)
          Text("Secondary Bar").tag(IconClickAction.secondaryBar)
          Text("Menu").tag(IconClickAction.menu)
        }
        Text("The menu is always one right-click away.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
      Section("When the pointer rests in the menu bar") {
        Toggle("Open the Secondary Bar", isOn: $model.config.secondaryBar.showOnHover)
        Toggle("Show the hidden items, when it rests on a cover", isOn: $model.config.curtain.revealOnHover)
          .disabled(!model.config.curtain.enabled)
        Text("Leave both off for things to open only when you click or press a hotkey.")
          .font(.callout)
          .foregroundStyle(.secondary)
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
