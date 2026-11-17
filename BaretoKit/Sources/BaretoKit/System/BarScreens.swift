import AppKit

/// Bridges AppKit's screens (origin bottom-left of the primary display, y up) to the global
/// display coordinates used by Accessibility and Quartz events (origin top-left, y down).
@MainActor
public enum BarScreens {
  private static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

  public static func current() -> [BarScreen] { NSScreen.screens.map(barScreen(for:)) }

  public static func main() -> BarScreen? { NSScreen.screens.first.map(barScreen(for:)) }

  public static func barScreen(for screen: NSScreen) -> BarScreen {
    let frame = flip(screen.frame)
    // With "Automatically hide and show the menu bar" on, the visible frame reaches the top
    // and this difference is zero, so the status bar thickness stands in.
    let measured = screen.frame.maxY - screen.visibleFrame.maxY
    let barHeight = max(measured, screen.safeAreaInsets.top, NSStatusBar.system.thickness)
    let notch = NotchGeometry.notchRect(
      screenFrame: frame,
      safeAreaTop: screen.safeAreaInsets.top,
      leftWidth: screen.auxiliaryTopLeftArea?.width,
      rightWidth: screen.auxiliaryTopRightArea?.width
    )
    return BarScreen(frame: frame, barHeight: barHeight, notch: notch)
  }

  public static func flip(_ rect: CGRect) -> CGRect {
    CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
  }

  public static func flip(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x, y: primaryHeight - point.y) }

  /// The pointer in global display coordinates.
  public static var pointerLocation: CGPoint { flip(NSEvent.mouseLocation) }
}
