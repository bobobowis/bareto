import SwiftUI

struct WidgetsPane: View {
  @EnvironmentObject private var model: AppModel
  @State private var selection: UUID?

  private var selectedIndex: Int? { model.config.widgets.firstIndex { $0.id == selection } }

  var body: some View {
    HSplitView {
      VStack(spacing: 0) {
        List(selection: $selection) {
          ForEach(model.config.widgets) { widget in
            Label(widget.name, systemImage: widget.symbol.isEmpty ? "textformat" : widget.symbol).tag(widget.id)
          }
          .onMove { model.config.widgets.move(fromOffsets: $0, toOffset: $1) }
        }
        Divider()
        HStack {
          Menu("Add", systemImage: "plus") {
            ForEach(BuiltinSource.allCases, id: \.self) { source in
              Button(source.title) { add(Widget(builtin: source)) }
            }
            Divider()
            Button("Script") {
              add(Widget(name: "Script", source: .script(command: "date +%H:%M"), template: "{output}", refresh: 30))
            }
          }
          .menuStyle(.borderlessButton)
          .fixedSize()
          Button("Delete", systemImage: "minus") {
            if let index = selectedIndex {
              model.config.widgets.remove(at: index)
              selection = nil
            }
          }
          .disabled(selectedIndex == nil)
          Spacer()
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(8)
      }
      .frame(minWidth: 170, idealWidth: 200, maxWidth: 260)

      if let index = selectedIndex {
        WidgetEditor(widget: $model.config.widgets[index])
      } else {
        VStack(spacing: 8) {
          Text("Widgets are your own menu bar items.").font(.headline)
          Text(
            "Show live data such as CPU, memory, what is playing or your next event, or the output of a script. Add one with +."
          )
          .multilineTextAlignment(.center)
          .foregroundStyle(.secondary)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
  }

  private func add(_ widget: Widget) {
    model.config.widgets.append(widget)
    selection = widget.id
  }
}

struct WidgetEditor: View {
  @Binding var widget: Widget

  var body: some View {
    Form {
      Section {
        TextField("Name", text: $widget.name)
      }
      Section("Data") {
        switch widget.source {
        case .builtin(let source, let option):
          Picker(
            "Source",
            selection: Binding(
              get: { source },
              set: { chosen in
                widget.source = .builtin(chosen, option: "")
                widget.template = chosen.defaultTemplate
                widget.symbol = chosen.defaultSymbol
                widget.refresh = chosen.defaultRefresh
              })
          ) {
            ForEach(BuiltinSource.allCases, id: \.self) { Text($0.title).tag($0) }
          }
          if source == .clock {
            TextField(
              "Time zone, e.g. Asia/Tokyo (empty for local)",
              text: Binding(get: { option }, set: { widget.source = .builtin(source, option: $0) })
            )
          }
          if source == .nextEvent {
            Text("macOS asks for calendar access the first time this widget runs.")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
          if source == .focus {
            Text("Focus state is reported to Bareto by a Shortcuts automation; see Integrations.")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        case .script(let command):
          TextField(
            "Shell command",
            text: Binding(get: { command }, set: { widget.source = .script(command: $0) })
          )
          .font(.body.monospaced())
          Text("The first line the command prints is available as {output}.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Stepper(
          "Refresh every \(Int(widget.refresh)) s",
          value: $widget.refresh,
          in: Widget.minimumRefresh...3600,
          step: widget.refresh < 10 ? 1 : 10
        )
      }
      Section("Appearance") {
        TextField("Text", text: $widget.template).font(.body.monospaced())
        Text("Available: " + widget.source.tokens.map { "{\($0)}" }.joined(separator: " "))
          .font(.caption)
          .foregroundStyle(.secondary)
        TextField("SF Symbol name (optional)", text: $widget.symbol)
        Picker("Show as", selection: $widget.display) {
          Text("Text").tag(WidgetDisplay.text)
          Text("Sparkline").tag(WidgetDisplay.sparkline)
          Text("Ring").tag(WidgetDisplay.ring)
        }
        .disabled(widget.gaugeToken == nil)
      }
      Section("When clicked") {
        ClickActionEditor(action: $widget.clickAction)
      }
    }
    .formStyle(.grouped)
  }
}

private struct ClickActionEditor: View {
  @Binding var action: WidgetAction

  private var kind: Int {
    switch action {
    case .none: 0
    case .openApp: 1
    case .openURL: 2
    case .runScript: 3
    case .runShortcut: 4
    case .scriptMenu: 5
    }
  }

  private var text: String {
    switch action {
    case .none: ""
    case .openApp(let value), .openURL(let value), .runScript(let value), .runShortcut(let value),
      .scriptMenu(let value):
      value
    }
  }

  private func make(_ kind: Int, _ text: String) -> WidgetAction {
    switch kind {
    case 1: .openApp(bundleID: text)
    case 2: .openURL(text)
    case 3: .runScript(command: text)
    case 4: .runShortcut(name: text)
    case 5: .scriptMenu(command: text)
    default: .none
    }
  }

  var body: some View {
    Picker("Action", selection: Binding(get: { kind }, set: { action = make($0, text) })) {
      Text("Nothing").tag(0)
      Text("Open an app").tag(1)
      Text("Open a link").tag(2)
      Text("Run a script").tag(3)
      Text("Run a shortcut").tag(4)
      Text("Show a menu from a script").tag(5)
    }
    if kind != 0 {
      TextField(
        ["", "App bundle identifier", "Link", "Shell command", "Shortcut name", "Shell command"][kind],
        text: Binding(get: { text }, set: { action = make(kind, $0) })
      )
      .font(kind == 3 || kind == 5 ? .body.monospaced() : .body)
    }
    if kind == 5 {
      Text(
        "Lines after “---” become menu entries. “Title | href=https://…” opens a link; “Title | shell=command” runs one."
      )
      .font(.caption)
      .foregroundStyle(.secondary)
    }
  }
}
