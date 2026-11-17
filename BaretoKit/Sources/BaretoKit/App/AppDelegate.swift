import AppKit

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
  private var model: AppModel!
  private var statusItem: AppStatusItemController!
  private var settingsWindow: SettingsWindowController!
  private var onboardingWindow: OnboardingWindowController!

  public func applicationDidFinishLaunching(_ notification: Notification) {
    model = AppModel(environment: .live())
    settingsWindow = SettingsWindowController(model: model)
    onboardingWindow = OnboardingWindowController(model: model)
    statusItem = AppStatusItemController(
      onOpenSettings: { [weak self] in self?.settingsWindow.show() },
      onQuit: { NSApp.terminate(nil) }
    )
    if !model.config.hasCompletedOnboarding || !model.hasRequiredPermissions {
      onboardingWindow.show()
    }
    Log.app.info("Bareto launched")
  }

  public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    settingsWindow.show()
    return false
  }

  public func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls { handle(url) }
  }

  private func handle(_ url: URL) {
    guard url.scheme == "bareto" else { return }
    switch url.host {
    case "diagnose":
      let snapshot = Diagnostics.snapshot(model: model, statusItemFrame: statusItem.frameOnScreen)
      Diagnostics.write(snapshot)
    case "settings":
      settingsWindow.show()
    default:
      Log.app.error("Unhandled URL: \(url.absoluteString, privacy: .public)")
    }
  }
}
