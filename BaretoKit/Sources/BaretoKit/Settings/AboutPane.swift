import AppKit
import SwiftUI

struct AboutPane: View {
  @EnvironmentObject private var updates: UpdateController
  @EnvironmentObject private var license: LicenseModel
  @State private var licenseText = ""
  @State private var crashReportCount = 0

  var body: some View {
    let info = Bundle.main.infoDictionary ?? [:]
    Form {
      Section {
        LabeledContent("Version", value: info["CFBundleShortVersionString"] as? String ?? "dev")
        LabeledContent("Build", value: info["CFBundleVersion"] as? String ?? "0")
        LabeledContent("macOS", value: ProcessInfo.processInfo.operatingSystemVersionString)
      }
      Section("Updates") {
        if updates.isAvailable {
          Toggle(
            "Check for updates automatically",
            isOn: Binding(get: { updates.automaticallyChecks }, set: { updates.automaticallyChecks = $0 })
          )
          Button("Check for Updates…") { updates.checkForUpdates() }
        } else {
          Text("This build has no update feed, so it never checks for updates.")
            .foregroundStyle(.secondary)
        }
      }
      Section("License") {
        LabeledContent("Status", value: license.state.summary)
        if license.state != .notRequired {
          TextField("Paste your license", text: $licenseText, axis: .vertical)
            .lineLimit(2...4)
            .font(.callout.monospaced())
          HStack {
            Button("Use License") {
              if license.enter(licenseText) { licenseText = "" }
            }
            .disabled(licenseText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if case .licensed = license.state {
              Button("Remove License") { license.remove() }
            }
          }
          if let error = license.lastError {
            Text(error).foregroundStyle(.red)
          }
        }
      }
      Section("Problem reports") {
        LabeledContent("Crash and hang reports kept on this Mac", value: "\(crashReportCount)")
        Button("Show Reports in Finder") {
          try? FileManager.default.createDirectory(at: CrashReports.directory, withIntermediateDirectories: true)
          NSWorkspace.shared.open(CrashReports.directory)
        }
        Text("Reports stay on this Mac. Nothing is sent anywhere unless you attach a file to a message yourself.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
      Section("Acknowledgements") {
        Text(
          "Bareto uses KeyboardShortcuts by Sindre Sorhus and Sparkle by the Sparkle Project, both under the MIT license."
        )
        .font(.callout)
        .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    .onAppear { crashReportCount = CrashReports.count() }
  }
}
