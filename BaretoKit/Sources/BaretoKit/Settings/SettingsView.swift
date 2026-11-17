import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
  case general
  case layout
  case secondaryBar
  case commandBar
  case appearance
  case spacing
  case profiles
  case triggers
  case widgets
  case notch
  case integrations
  case about

  var id: String { rawValue }

  var title: String {
    switch self {
    case .general: "General"
    case .layout: "Menu Bar Layout"
    case .secondaryBar: "Secondary Bar"
    case .commandBar: "Command Bar"
    case .appearance: "Appearance"
    case .spacing: "Spacing"
    case .profiles: "Profiles"
    case .triggers: "Triggers"
    case .widgets: "Widgets"
    case .notch: "Notch"
    case .integrations: "Integrations"
    case .about: "About"
    }
  }

  var symbolName: String {
    switch self {
    case .general: "gearshape"
    case .layout: "menubar.rectangle"
    case .secondaryBar: "rectangle.bottomthird.inset.filled"
    case .commandBar: "command"
    case .appearance: "paintbrush"
    case .spacing: "arrow.left.and.right"
    case .profiles: "square.stack.3d.up"
    case .triggers: "bolt"
    case .widgets: "gauge.with.dots.needle.33percent"
    case .notch: "macbook"
    case .integrations: "puzzlepiece.extension"
    case .about: "info.circle"
    }
  }
}

/// Which pane Settings shows. Shared so a URL or a menu command can open a specific pane.
@MainActor
final class SettingsNavigation: ObservableObject {
  @Published var selection: SettingsPane? = .general
}

struct SettingsView: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var navigation: SettingsNavigation

  var body: some View {
    NavigationSplitView {
      List(SettingsPane.allCases, selection: $navigation.selection) { pane in
        Label(pane.title, systemImage: pane.symbolName).tag(pane)
      }
      .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
    } detail: {
      detail(for: navigation.selection ?? .general)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .navigationTitle((navigation.selection ?? .general).title)
    }
    .alert(
      "Something went wrong",
      isPresented: Binding(get: { model.lastError != nil }, set: { if !$0 { model.lastError = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(model.lastError ?? "")
    }
  }

  @ViewBuilder
  private func detail(for pane: SettingsPane) -> some View {
    switch pane {
    case .general: GeneralPane()
    case .layout: LayoutPane()
    case .secondaryBar: SecondaryBarPane()
    case .commandBar: CommandBarPane()
    case .appearance: AppearancePane()
    case .spacing: SpacingPane()
    case .profiles: ProfilesPane()
    case .triggers: TriggersPane()
    case .widgets: WidgetsPane()
    case .notch: NotchPane()
    case .about: AboutPane()
    default: UnbuiltPane(pane: pane)
    }
  }
}

/// Stands in for a pane whose milestone has not landed yet.
struct UnbuiltPane: View {
  let pane: SettingsPane

  var body: some View {
    VStack(spacing: 10) {
      Image(systemName: pane.symbolName).font(.system(size: 34)).foregroundStyle(.secondary)
      Text(pane.title).font(.title2)
      Text("Not built yet.").foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

struct AboutPane: View {
  var body: some View {
    let info = Bundle.main.infoDictionary ?? [:]
    Form {
      LabeledContent("Version", value: info["CFBundleShortVersionString"] as? String ?? "dev")
      LabeledContent("Build", value: info["CFBundleVersion"] as? String ?? "0")
      LabeledContent("macOS", value: ProcessInfo.processInfo.operatingSystemVersionString)
    }
    .formStyle(.grouped)
  }
}
