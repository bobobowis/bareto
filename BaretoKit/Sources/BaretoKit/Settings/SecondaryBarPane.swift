import KeyboardShortcuts
import SwiftUI

struct SecondaryBarPane: View {
  @EnvironmentObject private var model: AppModel

  var body: some View {
    Form {
      Section {
        Toggle("Enable the Secondary Bar", isOn: $model.config.secondaryBar.enabled)
        Text("A floating strip under the menu bar with all your menu bar items, in the same groups as the Shelf.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
      Section("Opening it") {
        KeyboardShortcuts.Recorder("Show or hide the Secondary Bar", name: .toggleSecondaryBar)
        Toggle("Open when I click the Bareto icon", isOn: $model.config.secondaryBar.showOnIconClick)
        Toggle("Open when the pointer rests in the menu bar", isOn: $model.config.secondaryBar.showOnHover)
        if model.config.shelf.openOnIconClick, model.config.secondaryBar.showOnIconClick {
          Text(
            "The icon opens the Shelf at the moment. Turn that off in Items and Groups for the icon to open this bar."
          )
          .font(.callout)
          .foregroundStyle(.secondary)
        }
      }
      .disabled(!model.config.secondaryBar.enabled)
      Section("Position") {
        Picker("Position", selection: $model.config.secondaryBar.placement) {
          Text("Under the Bareto icon").tag(SecondaryBarPlacement.underIcon)
          Text("Left").tag(SecondaryBarPlacement.left)
          Text("Centered").tag(SecondaryBarPlacement.center)
          Text("Right").tag(SecondaryBarPlacement.right)
        }
      }
      .disabled(!model.config.secondaryBar.enabled)
      Section("Keyboard") {
        Text("← and → move between items, Return opens the selected item, Esc closes the bar.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
  }
}
