import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
  case general
  case shelf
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
    case .shelf: "Items and Groups"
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
    case .shelf: "square.grid.3x2"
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
    // A plain row of sidebar and pane, not a NavigationSplitView. The system split view sized
    // itself to a pane's whole content whenever the pane was more than one scroll view (a
    // notice above a list): 1897 points in a 580 point window, measured twice, and it ignored
    // the size it was offered. Plain stacks take the window's size.
    HStack(spacing: 0) {
      List(SettingsPane.allCases, selection: $navigation.selection) { pane in
        Label(pane.title, systemImage: pane.symbolName).tag(pane)
      }
      .listStyle(.sidebar)
      .frame(width: 210)
      Divider()
      VStack(alignment: .leading, spacing: 0) {
        Text(current.title)
          .font(.title2.weight(.semibold))
          .padding(.horizontal, 20)
          .padding(.vertical, 12)
          .accessibilityAddTraits(.isHeader)
        Divider()
        detail(for: current)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .frame(minWidth: 720, maxWidth: .infinity, minHeight: 460, maxHeight: .infinity)
    .alert(
      "Something went wrong",
      isPresented: Binding(get: { model.lastError != nil }, set: { if !$0 { model.lastError = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(model.lastError ?? "")
    }
  }

  private var current: SettingsPane { navigation.selection ?? .general }

  @ViewBuilder
  private func detail(for pane: SettingsPane) -> some View {
    switch pane {
    case .general: GeneralPane()
    case .shelf: ShelfPane()
    case .layout: LayoutPane()
    case .secondaryBar: SecondaryBarPane()
    case .commandBar: CommandBarPane()
    case .appearance: AppearancePane()
    case .spacing: SpacingPane()
    case .profiles: ProfilesPane()
    case .triggers: TriggersPane()
    case .widgets: WidgetsPane()
    case .notch: NotchPane()
    case .integrations: IntegrationsPane()
    case .about: AboutPane()
    }
  }
}
