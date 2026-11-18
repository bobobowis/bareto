import AppKit
import SwiftUI

/// Where each item lives: in the menu bar, or out of it in one of the Shelf's groups. Chosen
/// from a list, so nothing has to be dragged around the menu bar by hand.
struct ShelfPane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var store: MenuBarItemStore
  @EnvironmentObject private var editor: LayoutEditorModel

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if !model.grantedPermissions.contains(.accessibility) {
        NoticeBar(
          text: "Bareto needs the Accessibility permission to see and move your menu bar items.",
          actionTitle: "Grant…",
          action: { model.grant(.accessibility) }
        )
      }
      if let message = editor.message {
        NoticeBar(text: message, actionTitle: "Refresh", action: { Task { await editor.refresh() } })
      }
      Form {
        Section {
          Toggle("Clicking the Bareto icon opens the Shelf", isOn: $model.config.shelf.openOnIconClick)
        } footer: {
          Text(
            "The Shelf is a small panel under the Bareto icon with everything you keep out of the menu bar. With this off, a click brings the hidden items back into the menu bar instead."
          )
        }
        Section("Groups") {
          ForEach($model.config.shelf.groups) { $group in
            HStack {
              TextField("Group name", text: $group.name)
                .textFieldStyle(.roundedBorder)
              Button(role: .destructive) {
                model.config.shelf.groups.removeAll { $0.id == group.id }
              } label: {
                Image(systemName: "trash")
              }
              .buttonStyle(.borderless)
              .help("Delete this group. Its items stay hidden.")
              .accessibilityLabel("Delete group \(group.name)")
            }
          }
          Button("Add Group") {
            model.config.shelf.groups.append(ShelfGroup(name: "New Group"))
          }
        }
        Section {
          ForEach(items) { item in
            HStack(spacing: 10) {
              Image(
                nsImage: NSRunningApplication(processIdentifier: item.pid)?.icon ?? editor.images.image(for: item).image
              )
              .resizable()
              .aspectRatio(contentMode: .fit)
              .frame(width: 18, height: 18)
              Text(item.title)
              Spacer()
              Picker("Where \(item.title) lives", selection: placement(of: item)) {
                Text("Menu bar").tag(ShelfPlacement.menuBar)
                Text("Hidden").tag(ShelfPlacement.ungrouped)
                ForEach(model.config.shelf.groups) { group in
                  Text(group.name).tag(ShelfPlacement.group(group.id))
                }
              }
              .labelsHidden()
              .frame(width: 170)
              .disabled(editor.isApplying)
            }
          }
        } header: {
          HStack {
            Text("Items")
            if editor.isApplying {
              ProgressView().controlSize(.small)
              Text("Moving… leave the pointer where it is for a moment.")
                .font(.caption)
                .foregroundStyle(.secondary)
            }
          }
        } footer: {
          Text(
            "Bareto moves the item for you, which takes a second and briefly moves the pointer. It waits until you let go of the mouse."
          )
        }
      }
      .formStyle(.grouped)
    }
    .task { await editor.refresh() }
  }

  /// Other apps' items, in bar order. Apple's own (Wi-Fi, Control Center, the clock) cannot be
  /// moved and are left out.
  private var items: [MenuBarItem] {
    (store.sections.alwaysHidden + store.sections.hidden + store.sections.shown).filter {
      $0.baretoKind == nil && $0.id.bundleID != MenuBarTreeParser.agentBundleID
    }
  }

  private func isHidden(_ item: MenuBarItem) -> Bool {
    store.sections.section(of: item.id).map { $0 != .shown } ?? false
  }

  private func placement(of item: MenuBarItem) -> Binding<ShelfPlacement> {
    Binding(
      get: { ShelfLayout.placement(of: item.id, isHidden: isHidden(item), groups: model.config.shelf.groups) },
      set: { new in
        model.config.shelf.groups = ShelfLayout.groups(model.config.shelf.groups, placing: item.id, at: new)
        Task { await editor.move(item.id, to: new == .menuBar ? .shown : .hidden) }
      }
    )
  }
}
