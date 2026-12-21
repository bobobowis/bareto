import AppKit
import ScreenCaptureKit

public enum ItemImageSource: Equatable, Sendable {
  /// A live picture of the item, cropped from the menu bar. Needs Screen Recording.
  case live
  /// The owning app's icon: the fallback when Screen Recording is off.
  case appIcon
  case placeholder
}

public struct ItemImage {
  public var image: NSImage
  public var source: ItemImageSource
}

@MainActor
public protocol ScreenRegionCapturing: AnyObject {
  /// Captures `rect` (global display coordinates, top-left origin). Returns nil without permission.
  func capture(_ rect: CGRect) async -> CGImage?
}

/// Captures a screen region with ScreenCaptureKit. Status items have no windows of their own
/// on macOS 27, so an item's picture is cropped out of the display it sits on. Bareto's covers
/// are left out, so a hidden item shows as itself rather than as the bar's background.
public final class SystemScreenRegionCapture: ScreenRegionCapturing {
  public init() {}

  /// The covers sit just above the status items; Bareto's own status items stay in the picture.
  static var coverLevel: Int { Int(CGWindowLevelForKey(.statusWindow)) }

  public func capture(_ rect: CGRect) async -> CGImage? {
    guard CGPreflightScreenCaptureAccess(), rect.width > 0, rect.height > 0 else { return nil }
    do {
      let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
      guard let display = content.displays.first(where: { $0.frame.intersects(rect) }) else { return nil }
      let pid = ProcessInfo.processInfo.processIdentifier
      let covers = content.windows.filter {
        $0.owningApplication?.processID == pid && $0.windowLayer > Self.coverLevel
      }
      let filter = SCContentFilter(display: display, excludingWindows: covers)
      let configuration = SCStreamConfiguration()
      let local = rect.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
      let scale = CGFloat(filter.pointPixelScale)
      configuration.sourceRect = local
      configuration.width = Int(local.width * scale)
      configuration.height = Int(local.height * scale)
      configuration.showsCursor = false
      return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    } catch {
      Log.menuBar.error("Item capture failed: \(String(describing: error))")
      return nil
    }
  }
}

public final class FakeScreenRegionCapture: ScreenRegionCapturing {
  public var image: CGImage?
  public private(set) var requested: [CGRect] = []

  public init(image: CGImage? = nil) { self.image = image }

  public func capture(_ rect: CGRect) async -> CGImage? {
    requested.append(rect)
    return image
  }
}

/// Supplies the picture shown for an item in Settings, the Secondary Bar and the Command Bar.
@MainActor
public final class ItemImageProvider: ObservableObject {
  @Published public private(set) var images: [MenuItemID: ItemImage] = [:]

  private let capture: any ScreenRegionCapturing
  private let appIcon: (Int32) -> NSImage?

  public init(
    capture: any ScreenRegionCapturing,
    appIcon: @escaping (Int32) -> NSImage? = { NSRunningApplication(processIdentifier: $0)?.icon }
  ) {
    self.capture = capture
    self.appIcon = appIcon
  }

  public func image(for item: MenuBarItem) -> ItemImage {
    images[item.id] ?? fallback(for: item)
  }

  /// Refreshes pictures for `items`. Items that are out of the bar keep their last live picture.
  public func refresh(_ items: [MenuBarItem]) async {
    var updated: [MenuItemID: ItemImage] = [:]
    for item in items {
      if item.isOnScreen, let cgImage = await capture.capture(item.frame) {
        let image = NSImage(cgImage: cgImage, size: item.frame.size)
        updated[item.id] = ItemImage(image: image, source: .live)
      } else if let previous = images[item.id], previous.source == .live {
        updated[item.id] = previous
      } else {
        updated[item.id] = fallback(for: item)
      }
    }
    images = updated
  }

  private func fallback(for item: MenuBarItem) -> ItemImage {
    if let icon = appIcon(item.pid) {
      return ItemImage(image: icon, source: .appIcon)
    }
    let placeholder =
      NSImage(systemSymbolName: "app.dashed", accessibilityDescription: item.title) ?? NSImage()
    return ItemImage(image: placeholder, source: .placeholder)
  }
}
