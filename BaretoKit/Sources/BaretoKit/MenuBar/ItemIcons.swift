import AppKit

/// The icon shown for an item's app in the Shelf and in Settings.
@MainActor
enum ItemIcons {
  /// Icons for made-up apps, used only by the demo screenshots (`--demo-shots`).
  static var demo: [Int32: NSImage] = [:]

  static func icon(pid: Int32) -> NSImage? {
    demo[pid] ?? NSRunningApplication(processIdentifier: pid)?.icon
  }
}
