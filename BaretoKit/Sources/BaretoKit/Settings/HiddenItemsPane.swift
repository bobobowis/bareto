import AppKit
import KeyboardShortcuts
import SwiftUI

struct HiddenItemsPane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var store: MenuBarItemStore

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 22) {
        VStack(alignment: .leading, spacing: 6) {
          Toggle("Hide items behind a cover", isOn: $model.config.curtain.enabled)
          Text(
            "Bareto paints a copy of the menu bar's own background over the items you pick below. They keep their place, so nothing moves and no room is freed. Hidden items stay in the Shelf and the Secondary Bar."
          )
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          if model.config.curtain.enabled, !model.grantedPermissions.contains(.screenRecording) {
            Label(
              "Without the Screen Recording permission the cover is a blur, not an exact match. Grant it in General.",
              systemImage: "exclamationmark.triangle"
            )
            .font(.callout)
          }
        }

        VStack(alignment: .leading, spacing: 8) {
          Text("Showing them").font(.headline)
          KeyboardShortcuts.Recorder("Show or hide the hidden items", name: .toggleHidden)
          Toggle("Show when the pointer rests on a cover", isOn: $model.config.curtain.revealOnHover)
          // A menu of plain buttons, not a Picker: see the Items and Groups pane.
          HStack {
            Text("Hide again")
            Menu(delayTitle(model.config.curtain.rehideDelay)) {
              ForEach(delays, id: \.self) { delay in
                Button(delayTitle(delay)) { model.config.curtain.rehideDelay = delay }
              }
            }
            .frame(width: 230)
          }
          Text(
            "Clicking the ‹ marker in the menu bar also shows or hides them. Option-click it to see the always-hidden items too."
          )
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(!model.config.curtain.enabled)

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
              Menu {
                ForEach(CurtainPlacement.allCases, id: \.self) { choice in
                  Button {
                    model.config.curtain.place(item.id, at: choice)
                  } label: {
                    if choice == model.config.curtain.placement(of: item.id) {
                      Label(choice.title, systemImage: "checkmark")
                    } else {
                      Text(choice.title)
                    }
                  }
                }
              } label: {
                Text(model.config.curtain.placement(of: item.id).title)
              }
              .frame(width: 170)
              .accessibilityLabel("Visibility of \(item.title)")
            }
            Divider()
          }
        }
        .disabled(!model.config.curtain.enabled)

        VStack(alignment: .leading, spacing: 6) {
          Text("By position instead").font(.headline)
          Text(
            "Everything left of the ‹ marker is hidden too. To use that, hold ⌘ and drag the marker and the items yourself; Bareto does not drag."
          )
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          Toggle("Add a | marker: items left of it are always hidden", isOn: $model.config.curtain.alwaysHidden)
        }
        .disabled(!model.config.curtain.enabled)
      }
      .padding(20)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .onAppear { store.refresh() }
  }

  private let delays: [Double] = [5, 10, 30, 0]

  private func delayTitle(_ delay: Double) -> String {
    delay > 0 ? "After \(Int(delay)) seconds" : "Only when I ask"
  }

  /// Every item that is not Bareto's own, by name. Apple's are included: they can be covered too.
  private var items: [MenuBarItem] {
    store.items.filter { $0.baretoKind == nil }
      .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
  }
}
