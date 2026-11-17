import AppIntents
import BaretoKit

/// Points the App Intents metadata step at the intents defined in BaretoKit.
struct BaretoAppIntents: AppIntentsPackage {
  static var includedPackages: [any AppIntentsPackage.Type] { [BaretoIntentsPackage.self] }
}

/// The phrases Siri and Spotlight offer without any setup.
struct BaretoShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: SwitchProfileIntent(),
      phrases: [
        "Switch \(.applicationName) profile",
        "Switch \(.applicationName) to \(\.$profile)",
      ],
      shortTitle: "Switch Profile",
      systemImageName: "square.stack.3d.up"
    )
    AppShortcut(
      intent: RevealHiddenIntent(),
      phrases: ["Reveal hidden items in \(.applicationName)"],
      shortTitle: "Reveal Hidden Items",
      systemImageName: "eye"
    )
  }
}
