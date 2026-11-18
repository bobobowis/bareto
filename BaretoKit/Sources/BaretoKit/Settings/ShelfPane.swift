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
      // A plain scrolling stack, not a Form: with a long list a grouped Form made the whole
      // window's content jump out of place when a row changed.
      ScrollView {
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
                Picker("Group of \(item.title)", selection: placement(of: item)) {
                  if hides {
                    Text("Menu bar").tag(ShelfPlacement.menuBar)
                    Text("Hidden").tag(ShelfPlacement.ungrouped)
                  } else {
                    Text("No group").tag(ShelfPlacement.ungrouped)
                  }
                  ForEach(model.config.shelf.groups) { group in
                    Text(group.name).tag(ShelfPlacement.group(group.id))
                  }
                }
                .labelsHidden()
                .frame(width: 170)
                .disabled(busy)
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

  private func placement(of item: MenuBarItem) -> Binding<ShelfPlacement> {
    Binding(
      get: {
        // While the item is on its way, the row shows where it is going.
        desired[item.id]
          ?? ShelfLayout.placement(
            of: item.id,
            isHidden: !hides || isHidden(item),
            groups: model.config.shelf.groups
          )
      },
      set: { new in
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
    )
  }
}
