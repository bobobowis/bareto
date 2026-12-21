import AppKit
import KeyboardShortcuts
import SwiftUI

/// Which group each item is filed under. Nothing in the menu bar changes: the groups only
/// decide how the Shelf and the Secondary Bar list the items.
struct ShelfPane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var store: MenuBarItemStore
  @EnvironmentObject private var hotkeys: HotkeyCenter

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 22) {
        VStack(alignment: .leading, spacing: 6) {
          KeyboardShortcuts.Recorder("Show or hide the Shelf", name: .toggleShelf)
          KeyboardShortcuts.Recorder("Show or hide the Secondary Bar", name: .toggleSecondaryBar)
          Text(
            "The Shelf is a small panel under the Bareto icon with all your menu bar items in groups. Click an icon there to open that item. The Secondary Bar is the same list as a strip under the menu bar: ← and → move between items, Return opens one, Esc closes it. Bareto never moves anything in the menu bar itself."
          )
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        }

        VStack(alignment: .leading, spacing: 8) {
          Text("Groups").font(.headline)
          ForEach($model.config.shelf.groups) { $group in
            HStack {
              TextField("Group name", text: $group.name)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 260)
              Button(role: .destructive) {
                model.config.shelf.groups.removeAll { $0.id == group.id }
              } label: {
                Image(systemName: "trash")
              }
              .buttonStyle(.borderless)
              .help("Delete this group. Its items go back to no group.")
              .accessibilityLabel("Delete group \(group.name)")
            }
          }
          Button("Add Group") {
            model.config.shelf.groups.append(ShelfGroup(name: "New Group"))
          }
        }

        VStack(alignment: .leading, spacing: 8) {
          Text("Items").font(.headline)
          ForEach(items) { item in
            HStack(spacing: 10) {
              Image(nsImage: NSRunningApplication(processIdentifier: item.pid)?.icon ?? NSImage())
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 18, height: 18)
              Text(item.title)
              Spacer()
              KeyboardShortcuts.Recorder(for: .item(item.id))
                .help("Hotkey that opens \(item.title)")
                .onAppear { hotkeys.registerItem(item.id) }
              // A menu of plain buttons, not a Picker: a Picker wrote the choice into the
              // settings while SwiftUI was still drawing, which it does not allow.
              Menu {
                ForEach(choices, id: \.placement) { choice in
                  Button {
                    place(item, at: choice.placement)
                  } label: {
                    if choice.placement == placement(of: item) {
                      Label(choice.title, systemImage: "checkmark")
                    } else {
                      Text(choice.title)
                    }
                  }
                }
              } label: {
                Text(title(of: placement(of: item)))
              }
              .frame(width: 170)
              .accessibilityLabel("Group of \(item.title)")
            }
            Divider()
          }
        }
      }
      .padding(20)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .onAppear { store.refresh() }
  }

  /// Other apps' items, by name. Apple's own (Wi-Fi, Control Center, the clock) are left out.
  private var items: [MenuBarItem] {
    ShelfModel.items(in: store)
      .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
  }

  private var choices: [(placement: ShelfPlacement, title: String)] {
    [(.ungrouped, "No group")] + model.config.shelf.groups.map { (.group($0.id), $0.name) }
  }

  private func title(of placement: ShelfPlacement) -> String {
    choices.first { $0.placement == placement }?.title ?? "No group"
  }

  private func placement(of item: MenuBarItem) -> ShelfPlacement {
    ShelfLayout.placement(of: item.id, groups: model.config.shelf.groups)
  }

  private func place(_ item: MenuBarItem, at new: ShelfPlacement) {
    model.config.shelf.groups = ShelfLayout.groups(model.config.shelf.groups, placing: item.id, at: new)
  }
}
