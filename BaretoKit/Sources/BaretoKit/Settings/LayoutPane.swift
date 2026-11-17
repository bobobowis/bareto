import AppKit
import SwiftUI

struct LayoutPane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var store: MenuBarItemStore
  @EnvironmentObject private var reveal: RevealController

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if !model.grantedPermissions.contains(.accessibility) {
        notice(
          "Bareto needs the Accessibility permission to see your menu bar items.",
          action: ("Grant…", { model.grant(.accessibility) })
        )
      }
      Form {
        Section {
          Text(
            "Hold ⌘ and drag an item in the menu bar to move it. Items left of the first marker are hidden; items left of the second marker are always hidden."
          )
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          HStack {
            Button(reveal.state.hiddenShown ? "Hide Hidden Items" : "Show Hidden Items") {
              reveal.send(.toggleHidden)
            }
            Button(reveal.state.alwaysHiddenShown ? "Hide Always-Hidden Items" : "Show Always-Hidden Items") {
              reveal.send(.toggleAlwaysHidden)
            }
            Spacer()
            Button("Refresh") { store.refresh() }
          }
        }
        lane("Shown", items: store.sections.shown, empty: "Nothing is shown.")
        lane("Hidden", items: store.sections.hidden, empty: "Nothing is hidden yet.")
        lane("Always Hidden", items: store.sections.alwaysHidden, empty: "Nothing is always hidden.")
      }
      .formStyle(.grouped)
    }
    .onAppear { store.refresh() }
  }

  private func lane(_ title: String, items: [MenuBarItem], empty: String) -> some View {
    Section("\(title) (\(items.count))") {
      if items.isEmpty {
        Text(empty).foregroundStyle(.secondary)
      } else {
        ForEach(items) { item in
          HStack(spacing: 10) {
            AppIconView(pid: item.pid)
            VStack(alignment: .leading, spacing: 1) {
              Text(item.title)
              if item.title != item.ownerName {
                Text(item.ownerName).font(.caption).foregroundStyle(.secondary)
              }
            }
            Spacer()
            if !item.isOnScreen {
              Text("Out of view").font(.caption).foregroundStyle(.secondary)
            }
          }
          .accessibilityElement(children: .combine)
        }
      }
    }
  }

  private func notice(_ text: String, action: (String, () -> Void)) -> some View {
    HStack {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
      Text(text)
      Spacer()
      Button(action.0, action: action.1)
    }
    .padding(12)
    .background(.yellow.opacity(0.12))
  }
}

/// The owning app's icon: the stand-in for an item's live image when Screen Recording is off.
struct AppIconView: View {
  let pid: Int32

  var body: some View {
    if let icon = NSRunningApplication(processIdentifier: pid)?.icon {
      Image(nsImage: icon).resizable().frame(width: 20, height: 20)
    } else {
      Image(systemName: "app.dashed").frame(width: 20, height: 20).foregroundStyle(.secondary)
    }
  }
}
