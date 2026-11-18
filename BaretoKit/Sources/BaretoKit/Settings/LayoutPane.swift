import AppKit
import KeyboardShortcuts
import SwiftUI

struct LayoutPane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var store: MenuBarItemStore
  @EnvironmentObject private var reveal: RevealController
  @EnvironmentObject private var editor: LayoutEditorModel
  @EnvironmentObject private var navigation: SettingsNavigation
  @State private var selection: MenuItemID?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      MoveNotices()
      Toggle("Take items out of the menu bar", isOn: $model.config.shelf.hidesItems)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
      Divider()
      if !model.config.shelf.hidesItems {
        VStack(alignment: .leading, spacing: 10) {
          Text("Bareto is leaving your menu bar as it is.").font(.headline)
          Text(
            "Every item is in the Shelf, the panel under the Bareto icon, in the groups you choose. Turn the switch above on to also move items out of the bar. That needs room in the menu bar for all of them at once, which a small or notched screen may not have."
          )
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          Button("Choose Groups…") { navigation.selection = .shelf }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      } else {
        arranger
      }
    }
    .disabled(editor.isApplying)
    .task { await editor.refresh() }
  }

  @ViewBuilder
  private var arranger: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        Text(
          "Drag an item to another row, or select it and use the controls below. Each row mirrors a part of the menu bar, left to right."
        )
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        lane(.shown, title: "Shown", hint: "Always in the menu bar.")
        lane(.hidden, title: "Hidden", hint: "Appears when you reveal hidden items.")
        lane(
          .alwaysHidden, title: "Always Hidden",
          hint: "Stays out of the menu bar; reach it from the Secondary Bar or search.")
        if let selected = store.items.first(where: { $0.id == selection }) {
          ItemInspector(item: selected)
        }
      }
      .padding(20)
    }
    Divider()
    HStack {
      Button(reveal.state.hiddenShown ? "Hide Hidden Items" : "Show Hidden Items") { reveal.send(.toggleHidden) }
      Button(reveal.state.alwaysHiddenShown ? "Hide Always-Hidden Items" : "Show Always-Hidden Items") {
        reveal.send(.toggleAlwaysHidden)
      }
      Spacer()
      if editor.isApplying { ProgressView().controlSize(.small) }
      Button("Refresh") { Task { await editor.refresh() } }
    }
    .padding(12)
  }

  private func lane(_ section: MenuBarSection, title: String, hint: String) -> some View {
    let items = editor.items(in: section)
    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Text(title).font(.headline)
        Text("\(items.count)").foregroundStyle(.secondary)
        Text(hint).font(.caption).foregroundStyle(.secondary)
      }
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) {
          ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            ItemChip(item: item, image: editor.images.image(for: item), isSelected: selection == item.id)
              .onTapGesture { selection = item.id }
              .draggable(item.id.description)
              .dropDestination(for: String.self) { dropped, _ in
                drop(dropped, into: section, at: index)
              }
          }
          if items.isEmpty {
            Text("Drop items here").font(.callout).foregroundStyle(.tertiary).padding(.horizontal, 8)
          }
          Spacer(minLength: 40)
        }
        .padding(8)
        .frame(minHeight: 44)
      }
      .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
      .dropDestination(for: String.self) { dropped, _ in
        drop(dropped, into: section, at: nil)
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel("\(title) items")
    }
  }

  private func drop(_ dropped: [String], into section: MenuBarSection, at index: Int?) -> Bool {
    guard let description = dropped.first, let item = store.items.first(where: { $0.id.description == description })
    else { return false }
    Task { await editor.move(item.id, to: section, at: index) }
    return true
  }
}

/// The notices both item panes share: the missing permission, and why the last move failed.
/// A failure that this display makes unavoidable offers the way out in the notice itself.
struct MoveNotices: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var editor: LayoutEditorModel

  var body: some View {
    if !model.grantedPermissions.contains(.accessibility) {
      NoticeBar(
        text: "Bareto needs the Accessibility permission to see and move your menu bar items.",
        actionTitle: "Grant…",
        action: { model.grant(.accessibility) }
      )
    }
    if let message = editor.message {
      if editor.messageOffersShelf {
        NoticeBar(text: message, actionTitle: "Use the Shelf Instead", action: { editor.useShelfInstead() })
      } else {
        NoticeBar(text: message, actionTitle: "Refresh", action: { Task { await editor.refresh() } })
      }
    }
  }
}

struct NoticeBar: View {
  let text: String
  let actionTitle: String
  let action: () -> Void

  var body: some View {
    HStack {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
      Text(text).fixedSize(horizontal: false, vertical: true)
      Spacer()
      Button(actionTitle, action: action)
    }
    .padding(12)
    .background(.yellow.opacity(0.12))
  }
}

struct ItemChip: View {
  let item: MenuBarItem
  let image: ItemImage
  let isSelected: Bool

  var body: some View {
    Image(nsImage: image.image)
      .resizable()
      .aspectRatio(contentMode: .fit)
      .frame(height: 22)
      .frame(minWidth: 22)
      .padding(.horizontal, 6)
      .padding(.vertical, 4)
      .background(
        isSelected ? AnyShapeStyle(.tint.opacity(0.25)) : AnyShapeStyle(.background),
        in: RoundedRectangle(cornerRadius: 6)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 6).strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator))
      )
      .help(item.title == item.ownerName ? item.title : "\(item.title) — \(item.ownerName)")
      .accessibilityLabel(item.title)
      .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
  }
}

/// Keyboard-reachable controls for the selected item: everything dragging can do, plus options.
struct ItemInspector: View {
  @EnvironmentObject private var editor: LayoutEditorModel
  @EnvironmentObject private var hotkeys: HotkeyCenter
  let item: MenuBarItem

  var body: some View {
    let section = editor.layout.section(of: item.id) ?? .shown
    GroupBox {
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 10) {
          Image(nsImage: editor.images.image(for: item).image).resizable().frame(width: 22, height: 22)
          VStack(alignment: .leading) {
            Text(item.title).font(.headline)
            Text(item.ownerName).font(.caption).foregroundStyle(.secondary)
          }
        }
        if item.baretoKind == nil {
          Picker(
            "Section",
            selection: Binding(get: { section }, set: { target in Task { await editor.move(item.id, to: target) } })
          ) {
            Text("Shown").tag(MenuBarSection.shown)
            Text("Hidden").tag(MenuBarSection.hidden)
            Text("Always Hidden").tag(MenuBarSection.alwaysHidden)
          }
          .pickerStyle(.segmented)
          .frame(maxWidth: 360)
          HStack {
            Button("Move Left") { Task { await editor.nudge(item.id, by: -1) } }
            Button("Move Right") { Task { await editor.nudge(item.id, by: 1) } }
          }
          KeyboardShortcuts.Recorder("Hotkey to show and open", name: .item(item.id))
            .onAppear { hotkeys.registerItem(item.id) }
          Toggle(
            "Show briefly when this item changes",
            isOn: Binding(
              get: { editor.options(for: item.id).showOnUpdate },
              set: { enabled in
                var options = editor.options(for: item.id)
                options.showOnUpdate = enabled
                editor.setOptions(options)
              }
            )
          )
        } else {
          Text("This is one of Bareto's own items.").foregroundStyle(.secondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(6)
    }
  }
}
