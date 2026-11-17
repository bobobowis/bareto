import AppKit
import SwiftUI

/// Hosts a SwiftUI view in a regular window. An accessory app has no Dock icon, so every
/// window has to activate the app itself or it opens behind whatever is frontmost.
@MainActor
class HostedWindowController<Content: View>: NSObject, NSWindowDelegate {
  private var window: NSWindow?
  private let title: String
  private let size: NSSize
  private let resizable: Bool
  private let makeContent: () -> Content

  var onClose: (() -> Void)?

  init(title: String, size: NSSize, resizable: Bool, makeContent: @escaping () -> Content) {
    self.title = title
    self.size = size
    self.resizable = resizable
    self.makeContent = makeContent
  }

  var isVisible: Bool { window?.isVisible ?? false }

  func show() {
    if window == nil {
      var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
      if resizable { style.insert(.resizable) }
      let created = NSWindow(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: style,
        backing: .buffered,
        defer: false
      )
      created.title = title
      created.isReleasedWhenClosed = false
      let hosting = NSHostingController(rootView: makeContent())
      // By default the hosting controller resizes the window to the content's ideal size,
      // which for a scrolling pane is its full height: taller than the screen.
      hosting.sizingOptions = []
      created.contentViewController = hosting
      created.setContentSize(size)
      created.contentMinSize = resizable ? NSSize(width: 720, height: 460) : size
      created.center()
      created.delegate = self
      window = created
    }
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }

  func close() { window?.close() }

  func windowWillClose(_ notification: Notification) {
    // Dropping the window releases the SwiftUI tree, so nothing keeps observing while closed.
    window = nil
    onClose?()
  }
}

@MainActor
final class SettingsWindowController {
  private let controller: HostedWindowController<AnyView>
  private let navigation = SettingsNavigation()

  /// `inject` attaches the app's shared objects to the settings view.
  init(inject: @escaping (SettingsView) -> AnyView) {
    let navigation = navigation
    controller = HostedWindowController(
      title: "Bareto Settings",
      size: NSSize(width: 860, height: 580),
      resizable: true
    ) {
      AnyView(inject(SettingsView()).environmentObject(navigation))
    }
  }

  func show(pane: SettingsPane? = nil) {
    if let pane { navigation.selection = pane }
    controller.show()
  }
}
