import KeyboardShortcuts
import SwiftUI

struct SecondaryBarPane: View {
  @EnvironmentObject private var model: AppModel

  var body: some View {
    Form {
      Section {
        Toggle("Enable the Secondary Bar", isOn: $model.config.secondaryBar.enabled)
        Text("A floating strip under the menu bar that holds the items you keep out of it.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
      Section("Opening it") {
        KeyboardShortcuts.Recorder("Show or hide the Secondary Bar", name: .toggleSecondaryBar)
        Toggle("Open when I click the Bareto icon", isOn: $model.config.secondaryBar.showOnIconClick)
        Toggle("Open when the pointer rests in the menu bar", isOn: $model.config.secondaryBar.showOnHover)
      }
      .disabled(!model.config.secondaryBar.enabled)
      Section("Contents and position") {
        Toggle("Include always-hidden items", isOn: $model.config.secondaryBar.includeAlwaysHidden)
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

struct NotchPane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var notch: NotchController

  var body: some View {
    Form {
      Section {
        if notch.hasNotch {
          LabeledContent("Items the notch or a crowded bar is covering", value: "\(notch.blocked.count)")
          if !notch.blocked.isEmpty {
            Text(notch.blocked.map(\.title).joined(separator: ", "))
              .font(.callout)
              .foregroundStyle(.secondary)
          }
        } else {
          Text(
            "No display with a notch is connected. These settings also apply when a crowded bar pushes items out of view."
          )
          .foregroundStyle(.secondary)
        }
      }
      Section("When items are covered") {
        Toggle("Offer them in the Secondary Bar", isOn: $model.config.notch.showBlockedInSecondaryBar)
        Toggle("Move them to the hidden section automatically", isOn: $model.config.notch.hideBlockedAutomatically)
      }
      Section("Actions") {
        HStack {
          Button("Hide Covered Items Now") { Task { await notch.hideBlockedItems() } }
            .disabled(notch.blocked.isEmpty || notch.isWorking)
          Button("Restore Saved Layout") { Task { await notch.restoreSavedLayout() } }
            .disabled(notch.isWorking)
          Button("Swap Shown and Hidden") { Task { await notch.swapShownAndHidden() } }
            .disabled(notch.isWorking)
          if notch.isWorking { ProgressView().controlSize(.small) }
        }
        KeyboardShortcuts.Recorder("Swap shown and hidden items", name: .swapSections)
        if let message = notch.message {
          Text(message).font(.callout).foregroundStyle(.secondary)
        }
      }
    }
    .formStyle(.grouped)
    .onAppear { notch.refresh() }
  }
}
