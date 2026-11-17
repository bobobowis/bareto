import AppKit
import KeyboardShortcuts
import SwiftUI

/// Shows the Command Bar panel and routes its keys.
@MainActor
final class CommandBarController {
  private let model: CommandBarModel
  private var panel: KeyablePanel?
  private var keyMonitor: Any?
  private var outsideClickMonitor: Any?
  private let size = NSSize(width: 640, height: 420)

  init(model: CommandBarModel) {
    self.model = model
    model.handlers.dismiss = { [weak self] in self?.hide() }
  }

  var isVisible: Bool { panel?.isVisible ?? false }

  func toggle() {
    if isVisible { hide() } else { show() }
  }

  func show() {
    model.reset()
    let panel = panel ?? makePanel()
    self.panel = panel
    let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    if let visible = screen?.visibleFrame {
      // A little above centre, where the eye already rests.
      let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2 + visible.height * 0.12)
      panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }
    panel.orderFrontRegardless()
    panel.makeKey()
    installMonitors()
  }

  func hide() {
    for monitor in [keyMonitor, outsideClickMonitor].compactMap({ $0 }) { NSEvent.removeMonitor(monitor) }
    keyMonitor = nil
    outsideClickMonitor = nil
    panel?.orderOut(nil)
  }

  private func makePanel() -> KeyablePanel {
    let panel = KeyablePanel(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.level = .modalPanel
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    panel.contentView = NSHostingView(rootView: CommandBarView().environmentObject(model))
    panel.setAccessibilityLabel("Bareto Command Bar")
    return panel
  }

  private func installMonitors() {
    guard keyMonitor == nil else { return }
    // The search field is first responder and would swallow the arrows and Return itself, so
    // navigation keys are picked off before they reach it.
    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      let handled = MainActor.assumeIsolated { self?.handleKey(event) == true }
      return handled ? nil : event
    }
    outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] _ in
      MainActor.assumeIsolated { self?.hide() }
    }
  }

  private func handleKey(_ event: NSEvent) -> Bool {
    guard isVisible else { return false }
    let command = event.modifierFlags.contains(.command)
    if command, let digit = Int(event.charactersIgnoringModifiers ?? ""), (1...9).contains(digit) {
      Task { await model.runQuickPick(digit) }
      return true
    }
    switch event.keyCode {
    case PanelKey.downArrow:
      model.moveSelection(by: 1)
    case PanelKey.upArrow:
      model.moveSelection(by: -1)
    case PanelKey.returnKey, PanelKey.enter:
      Task { await model.runSelected() }
    case PanelKey.tab:
      Task { await model.drillIntoSelected() }
    case PanelKey.escape:
      if !model.leaveMenu() { hide() }
    default:
      return false
    }
    return true
  }
}

struct CommandBarView: View {
  @EnvironmentObject private var model: CommandBarModel
  @FocusState private var searchFocused: Bool

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        if let item = model.drilledItem {
          Text(item.title)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.tint.opacity(0.25), in: Capsule())
        }
        TextField(
          model.drilledItem == nil ? "Search menu bar items, profiles, clipboard" : "Search this menu",
          text: $model.query
        )
        .textFieldStyle(.plain)
        .font(.title3)
        .focused($searchFocused)
        .accessibilityLabel("Search")
      }
      .padding(14)
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 2) {
            ForEach(Array(model.results.enumerated()), id: \.element.id) { index, result in
              if index == 0 || model.results[index - 1].section != result.section {
                Text(result.section.rawValue)
                  .font(.caption)
                  .foregroundStyle(.secondary)
                  .padding(.horizontal, 10)
                  .padding(.top, 8)
              }
              row(result, index: index).id(result.id)
            }
            if model.results.isEmpty {
              Text("No matches").foregroundStyle(.secondary).padding(14)
            }
          }
          .padding(6)
        }
        .onChange(of: model.selectedIndex) { _, _ in
          if let selected = model.selected { proxy.scrollTo(selected.id) }
        }
      }
      Divider()
      Text("↑↓ move   ⏎ open   ⇥ search inside a menu   ⌘1–9 quick pick   esc close")
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(8)
    }
    .frame(width: 640, height: 420)
    .modifier(GlassBackground(cornerRadius: 16))
    .onAppear { searchFocused = true }
  }

  private func row(_ result: CommandBarResult, index: Int) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 1) {
        Text(result.title).lineLimit(1)
        if let subtitle = result.subtitle {
          Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
      }
      Spacer()
      if index < 9 {
        Text("⌘\(index + 1)").font(.caption).foregroundStyle(.tertiary)
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .background(
      index == model.selectedIndex ? AnyShapeStyle(.tint.opacity(0.3)) : AnyShapeStyle(.clear),
      in: RoundedRectangle(cornerRadius: 7)
    )
    .contentShape(Rectangle())
    .onTapGesture {
      Task { await model.run(at: index) }
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(index == model.selectedIndex ? [.isButton, .isSelected] : .isButton)
  }
}

struct CommandBarPane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var clipboard: ClipboardHistory

  var body: some View {
    Form {
      Section("Opening it") {
        KeyboardShortcuts.Recorder("Show the Command Bar", name: .toggleCommandBar)
        Text(
          "Search every menu bar item, the entries inside its menu, your profiles and Bareto's actions from the keyboard."
        )
        .font(.callout)
        .foregroundStyle(.secondary)
      }
      Section("Clipboard history") {
        Toggle("Keep a history of text I copy", isOn: $model.config.commandBar.clipboardHistoryEnabled)
        Stepper(
          "Remember the last \(model.config.commandBar.clipboardLimit) copies",
          value: $model.config.commandBar.clipboardLimit,
          in: 10...500,
          step: 10
        )
        .disabled(!model.config.commandBar.clipboardHistoryEnabled)
        HStack {
          Text("\(clipboard.entries.count) kept in memory").foregroundStyle(.secondary)
          Spacer()
          Button("Clear History") { clipboard.clear() }.disabled(clipboard.entries.isEmpty)
        }
        Text(
          "History stays in memory on this Mac and is erased when Bareto quits. Content that apps mark as concealed, such as passwords from a password manager, is never kept."
        )
        .font(.callout)
        .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
  }
}
