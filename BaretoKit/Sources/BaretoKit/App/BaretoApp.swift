import AppKit

public enum BaretoApp {
  @MainActor
  public static func run() -> Never {
    if CommandLine.arguments.contains("--diagnose") {
      let model = AppModel(environment: .live())
      print(Diagnostics.json(Diagnostics.snapshot(model: model, statusItemFrame: nil)))
      exit(0)
    }
    if let flag = CommandLine.arguments.firstIndex(of: "--demo-shots") {
      let arguments = CommandLine.arguments
      let folder = arguments.indices.contains(flag + 1) ? arguments[flag + 1] : "demo-shots"
      let application = NSApplication.shared
      let delegate = DemoShots(output: URL(fileURLWithPath: folder))
      application.delegate = delegate
      application.run()
      exit(0)
    }
    // Two copies (say one in /Applications and one in a build folder) would each put their own
    // icon and widgets in the bar. The copy already running stays.
    let current = NSRunningApplication.current
    let others = NSRunningApplication.runningApplications(withBundleIdentifier: BaretoItems.bundleID)
    if others.contains(where: { $0.processIdentifier != current.processIdentifier }) {
      Log.app.notice("Another copy of Bareto is already running; this one quits.")
      exit(0)
    }
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    application.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { application.run() }
    exit(0)
  }
}
