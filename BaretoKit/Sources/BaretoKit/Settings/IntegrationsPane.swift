import AppKit
import SwiftUI

struct IntegrationsPane: View {
  private let links: [(String, BaretoCommand)] = [
    ("Switch to a profile", .switchProfile("Focus")),
    ("Show an item", .showItem("Dropbox")),
    ("Hide an item", .hideItem("Dropbox")),
    ("Open an item's menu", .openItem("Dropbox")),
    ("Reveal hidden items", .revealHidden),
    ("Hide them again", .hideHidden),
    ("Open the Command Bar", .showCommandBar),
    ("Report that a Focus turned on", .setFocus(true)),
  ]

  private let scripts = [
    #"tell application "Bareto" to activate profile "Focus""#,
    #"tell application "Bareto" to show item "Dropbox""#,
    #"tell application "Bareto" to open item "Dropbox""#,
    #"tell application "Bareto" to reveal hidden items"#,
    #"tell application "Bareto" to list profiles"#,
    #"tell application "Bareto" to set focus state true"#,
  ]

  var body: some View {
    Form {
      Section("Shortcuts and Siri") {
        Text(
          "Bareto adds these actions to the Shortcuts app: Switch Menu Bar Profile, Get Menu Bar Profiles, Change Menu Bar Item, Reveal Hidden Menu Bar Items and Set Focus State."
        )
        .fixedSize(horizontal: false, vertical: true)
        Text("Siri understands “Switch Bareto profile” and “Reveal hidden items in Bareto”.")
          .foregroundStyle(.secondary)
      }
      Section("Focus") {
        Text(
          "macOS does not let apps read which Focus is on. To use Focus in triggers, open Shortcuts → Automation, add “When a Focus turns on” with the action Set Focus State (on), and a second one for “turns off”."
        )
        .fixedSize(horizontal: false, vertical: true)
      }
      Section("Links") {
        ForEach(links, id: \.0) { title, command in
          CopyableRow(title: title, code: CommandURL.url(for: command)?.absoluteString ?? "")
        }
        Text(
          "Open a link from Terminal with `open`, from a script, or from any launcher. Item names match the item's title or its app's name."
        )
        .font(.callout)
        .foregroundStyle(.secondary)
      }
      Section("AppleScript") {
        ForEach(scripts, id: \.self) { script in
          CopyableRow(title: nil, code: script)
        }
      }
    }
    .formStyle(.grouped)
  }
}

private struct CopyableRow: View {
  let title: String?
  let code: String

  var body: some View {
    HStack {
      VStack(alignment: .leading, spacing: 2) {
        if let title { Text(title) }
        Text(code).font(.callout.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
      }
      Spacer()
      Button("Copy", systemImage: "doc.on.doc") {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
      .accessibilityLabel("Copy \(title ?? code)")
    }
  }
}
