import AppKit
import ScreenCaptureKit

@MainActor
public protocol BarBackdropCapturing: AnyObject {
  /// A picture of what lies behind the menu bar's contents in `rect` (global display
  /// coordinates, top-left origin): the wallpaper and anything drawn under the bar, without the
  /// bar's own text and icons. Returns nil without the Screen Recording permission.
  func backdrop(of rect: CGRect) async -> CGImage?
}

/// Captures the display with every window at or above the menu bar's level left out.
public final class SystemBarBackdropCapture: BarBackdropCapturing {
  public init() {}

  static var menuBarLevel: Int { Int(CGWindowLevelForKey(.mainMenuWindow)) }

  public func backdrop(of rect: CGRect) async -> CGImage? {
    guard CGPreflightScreenCaptureAccess(), rect.width > 0, rect.height > 0 else { return nil }
    do {
      let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
      guard let display = content.displays.first(where: { $0.frame.intersects(rect) }) else { return nil }
      let above = content.windows.filter { $0.windowLayer >= Self.menuBarLevel }
      let filter = SCContentFilter(display: display, excludingWindows: above)
      let configuration = SCStreamConfiguration()
      let local = rect.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
      let scale = CGFloat(filter.pointPixelScale)
      configuration.sourceRect = local
      configuration.width = Int(local.width * scale)
      configuration.height = Int(local.height * scale)
      configuration.showsCursor = false
      return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    } catch {
      Log.menuBar.error("Backdrop capture failed: \(String(describing: error))")
      return nil
    }
  }

  /// The windows that overlap `rect`, for working out how a macOS version builds its bar.
  public func describeWindows(over rect: CGRect) async -> [String] {
    guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    else { return [] }
    return content.windows.filter { $0.frame.intersects(rect) }.map {
      "layer=\($0.windowLayer) owner=\($0.owningApplication?.bundleIdentifier ?? "?") "
        + "title=\($0.title ?? "") frame=\($0.frame)"
    }
  }
}

public final class FakeBarBackdropCapture: BarBackdropCapturing {
  public var image: CGImage?
  public private(set) var requested: [CGRect] = []

  public init(image: CGImage? = nil) { self.image = image }

  public func backdrop(of rect: CGRect) async -> CGImage? {
    requested.append(rect)
    return image
  }
}
