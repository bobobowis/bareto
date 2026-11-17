import AppKit

public enum BaretoApp {
  @MainActor
  public static func run() -> Never {
    if CommandLine.arguments.contains("--diagnose") {
      let model = AppModel(environment: .live())
      print(Diagnostics.json(Diagnostics.snapshot(model: model, statusItemFrame: nil)))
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
