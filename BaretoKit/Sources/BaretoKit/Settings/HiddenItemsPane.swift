import KeyboardShortcuts
import SwiftUI

struct HiddenItemsPane: View {
  @EnvironmentObject private var model: AppModel

  var body: some View {
    Form {
      Section {
        Toggle("Hide items behind a cover", isOn: $model.config.curtain.enabled)
        Text(
          """
          Bareto adds a ‹ marker to the menu bar and covers everything left of it with a copy of the \
          bar's own background. Hold ⌘ and drag the items you want hidden to the left of the marker. \
          Bareto moves nothing itself. Hidden items stay in the Shelf and the Secondary Bar.
          """
        )
        .font(.callout)
        .foregroundStyle(.secondary)
        if model.config.curtain.enabled, !model.grantedPermissions.contains(.screenRecording) {
          Label(
            "Without the Screen Recording permission the cover is a blur, not an exact match. Grant it in General.",
            systemImage: "exclamationmark.triangle"
          )
          .font(.callout)
        }
      }
      Section("Showing them") {
        Text("Click the ‹ marker to show or hide the hidden items.")
          .font(.callout)
          .foregroundStyle(.secondary)
        KeyboardShortcuts.Recorder("Show or hide the hidden items", name: .toggleHidden)
        Toggle("Show when the pointer rests on the cover", isOn: $model.config.curtain.revealOnHover)
        Picker("Hide again", selection: $model.config.curtain.rehideDelay) {
          Text("After 5 seconds").tag(5.0)
          Text("After 10 seconds").tag(10.0)
          Text("After 30 seconds").tag(30.0)
          Text("Only when I click the marker").tag(0.0)
        }
      }
      .disabled(!model.config.curtain.enabled)
      Section("Always hidden") {
        Toggle("Add a second marker for always-hidden items", isOn: $model.config.curtain.alwaysHidden)
        Text(
          """
          Items left of the | marker stay covered when the hidden items show. Option-click the ‹ marker \
          to see everything, the | marker included, and drag items across it.
          """
        )
        .font(.callout)
        .foregroundStyle(.secondary)
      }
      .disabled(!model.config.curtain.enabled)
      Section("Limits") {
        Text(
          """
          Covered items keep their place, so no room is freed. In a full-screen app the cover is not \
          shown. A new marker starts at the far left, where it hides nothing.
          """
        )
        .font(.callout)
        .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
  }
}
