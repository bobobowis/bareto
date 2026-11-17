import CoreGraphics

/// A display as far as the menu bar is concerned. Coordinates are global, origin top-left.
public struct BarScreen: Equatable, Sendable {
  public var frame: CGRect
  public var barHeight: CGFloat
  /// The camera housing, when the display has one.
  public var notch: CGRect?

  public init(frame: CGRect, barHeight: CGFloat, notch: CGRect? = nil) {
    self.frame = frame
    self.barHeight = barHeight
    self.notch = notch
  }

  public var barRect: CGRect { CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: barHeight) }
}

public enum NotchGeometry {
  /// The notch is the gap between the two usable strips either side of the camera housing.
  /// `leftWidth` and `rightWidth` are the widths of `NSScreen.auxiliaryTopLeftArea` and
  /// `auxiliaryTopRightArea`; a display without a notch reports neither.
  public static func notchRect(
    screenFrame: CGRect,
    safeAreaTop: CGFloat,
    leftWidth: CGFloat?,
    rightWidth: CGFloat?
  ) -> CGRect? {
    guard safeAreaTop > 0, let leftWidth, let rightWidth else { return nil }
    let width = screenFrame.width - leftWidth - rightWidth
    guard width > 0 else { return nil }
    return CGRect(x: screenFrame.minX + leftWidth, y: screenFrame.minY, width: width, height: safeAreaTop)
  }

  /// Items meant to be visible that the user cannot actually see: under the notch, or dropped
  /// from the bar because the app menus and the notch left no room.
  public static func blockedItems(_ shown: [MenuBarItem], on screen: BarScreen) -> [MenuBarItem] {
    shown.filter { item in
      if !item.isOnScreen { return true }
      guard let notch = screen.notch else { return false }
      return item.frame.intersects(notch)
    }
  }

  public static func screen(containing point: CGPoint, in screens: [BarScreen]) -> BarScreen? {
    screens.first { $0.frame.contains(point) }
  }

  public static func isInBar(_ point: CGPoint, screens: [BarScreen]) -> Bool {
    screens.contains { $0.barRect.contains(point) }
  }
}

public enum SecondaryBarPlacement: String, Codable, CaseIterable, Sendable {
  case underIcon
  case left
  case center
  case right
}

public enum SecondaryBarGeometry {
  public static let gap: CGFloat = 4
  public static let margin: CGFloat = 8

  /// Top-left origin of the panel, just below the menu bar and kept inside the screen.
  public static func origin(
    panelSize: CGSize,
    screen: BarScreen,
    placement: SecondaryBarPlacement,
    anchorX: CGFloat?
  ) -> CGPoint {
    let minX = screen.frame.minX + margin
    let maxX = max(minX, screen.frame.maxX - margin - panelSize.width)
    let wanted: CGFloat =
      switch placement {
      case .left: minX
      case .right: maxX
      case .center: screen.frame.midX - panelSize.width / 2
      // Right-aligned under the icon, so the panel grows towards the items it stands in for.
      case .underIcon: (anchorX ?? screen.frame.maxX) - panelSize.width
      }
    return CGPoint(x: min(max(wanted, minX), maxX), y: screen.frame.minY + screen.barHeight + gap)
  }
}
