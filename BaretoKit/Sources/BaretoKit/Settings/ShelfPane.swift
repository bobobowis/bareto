import AppKit
import SwiftUI

/// Where each item lives: in the menu bar, or out of it in one of the Shelf's groups. Chosen
/// from a list, so nothing has to be dragged around the menu bar by hand.
struct ShelfPane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var store: MenuBarItemStore
  @EnvironmentObject private var editor: LayoutEditorModel

  var body: some View {
    // The scroll view is the whole pane and the notices sit inside it. With a notice above the
    // scroll view, the split view stopped treating the list as its scroller and grew to the
    // list's full height: 2220 points in a 580 point window, measured.
    ScrollView {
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
        VStack(alignment: .leading, spacing: 22) {
          VStack(alignment: .leading, spacing: 6) {
            Toggle("Clicking the Bareto icon opens the Shelf", isOn: $model.config.shelf.openOnIconClick)
            Text(
              "The Shelf is a small panel under the Bareto icon with your menu bar items in groups. Click an icon there to open that item."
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
                .help("Delete this group. Its items stay hidden.")
                .accessibilityLabel("Delete group \(group.name)")
              }
            }
            Button("Add Group") {
              model.config.shelf.groups.append(ShelfGroup(name: "New Group"))
            }
          }

          VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
              Text("Items").font(.headline)
              if busy {
                ProgressView().controlSize(.small)
                Text("Moving… leave the mouse and keyboard alone for a moment.")
                  .font(.callout)
                  .foregroundStyle(.secondary)
              }
            }
            ForEach(items) { item in
              HStack(spacing: 10) {
                Image(
                  nsImage: NSRunningApplication(processIdentifier: item.pid)?.icon
                    ?? editor.images.image(for: item).image
                )
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 18, height: 18)
                Text(item.title)
                Spacer()
                // A menu of plain buttons, not a Picker: a Picker wrote the choice into the
                // settings while SwiftUI was still drawing, which it does not allow, and the
                // window's contents ended up out of place.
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
                .disabled(busy)
                .accessibilityLabel("Group of \(item.title)")
              }
              Divider()
            }
          }

          VStack(alignment: .leading, spacing: 6) {
            Text("Advanced").font(.headline)
            Toggle("Also take grouped and hidden items out of the menu bar", isOn: $model.config.shelf.hidesItems)
            Text(
              "Off, Bareto never touches the menu bar: the Shelf simply lists every item, wherever macOS shows it. On, Bareto moves items out of the bar by dragging them, because macOS offers no other way. It waits until you have let go of the mouse and keyboard, the pointer moves by itself for a second, and it does not always succeed."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
          }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .task { await editor.refresh() }
  }

  /// Other apps' items, in bar order. Apple's own (Wi-Fi, Control Center, the clock) cannot be
  /// moved and are left out.
  private var items: [MenuBarItem] { frozen ?? liveItems }

  private var liveItems: [MenuBarItem] {
    (store.sections.alwaysHidden + store.sections.hidden + store.sections.shown)
      .filter { $0.baretoKind == nil && $0.id.bundleID != MenuBarTreeParser.agentBundleID }
      .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
  }

  private var hides: Bool { model.config.shelf.hidesItems }
  @State private var pending = 0
  @State private var desired: [MenuItemID: ShelfPlacement] = [:]
  private var busy: Bool { pending > 0 || editor.isApplying }

  /// The list as it was when a move began. While Bareto drags, every section is on view and
  /// items change places; the rows should not jump about under the pointer meanwhile.
  @State private var frozen: [MenuBarItem]?

  private func isHidden(_ item: MenuBarItem) -> Bool {
    store.sections.section(of: item.id).map { $0 != .shown } ?? false
  }

  private var choices: [(placement: ShelfPlacement, title: String)] {
    let fixed: [(ShelfPlacement, String)] =
      hides ? [(.menuBar, "Menu bar"), (.ungrouped, "Hidden")] : [(.ungrouped, "No group")]
    return fixed + model.config.shelf.groups.map { (.group($0.id), $0.name) }
  }

  private func title(of placement: ShelfPlacement) -> String {
    choices.first { $0.placement == placement }?.title ?? "No group"
  }

  private func placement(of item: MenuBarItem) -> ShelfPlacement {
    // While the item is on its way, the row shows where it is going.
    desired[item.id]
      ?? ShelfLayout.placement(
        of: item.id,
        isHidden: !hides || isHidden(item),
        groups: model.config.shelf.groups
      )
  }

  private func place(_ item: MenuBarItem, at new: ShelfPlacement) {
    let wasHidden = isHidden(item)
    model.config.shelf.groups = ShelfLayout.groups(model.config.shelf.groups, placing: item.id, at: new)
    // Nothing moves unless Bareto is asked to hide items, and changing group needs no move
    // either: the item is out of the bar already.
    guard hides, wasHidden != (new != .menuBar) else { return }
    frozen = frozen ?? liveItems
    desired[item.id] = new
    pending += 1
    Task {
      await editor.move(item.id, to: new == .menuBar ? .shown : .hidden)
      desired[item.id] = nil
      pending -= 1
      if pending == 0 { frozen = nil }
    }
  }
}
