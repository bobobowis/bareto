import CoreGraphics
import Foundation

public struct RGBA: Codable, Equatable, Hashable, Sendable {
  public var red: Double
  public var green: Double
  public var blue: Double
  public var alpha: Double

  public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
    self.red = red
    self.green = green
    self.blue = blue
    self.alpha = alpha
  }

  public static let clear = RGBA(red: 0, green: 0, blue: 0, alpha: 0)
}

public struct BarColors: Codable, Equatable, Sendable {
  public var tint: RGBA
  /// The far end of a gradient.
  public var secondary: RGBA
  public var border: RGBA

  public init(tint: RGBA, secondary: RGBA, border: RGBA) {
    self.tint = tint
    self.secondary = secondary
    self.border = border
  }
}

public enum BarStyleKind: String, Codable, CaseIterable, Sendable {
  case none
  case glass
  case pills
  case outline
  case gradient
  case solid

  public var title: String {
    switch self {
    case .none: "System default"
    case .glass: "Glass"
    case .pills: "Pills"
    case .outline: "Outline"
    case .gradient: "Gradient"
    case .solid: "Solid"
    }
  }
}

public struct BarStyle: Codable, Equatable, Sendable {
  public var kind: BarStyleKind
  public var light: BarColors
  public var dark: BarColors
  public var borderWidth: Double
  public var shadow: Bool
  public var cornerRadius: Double
  /// Draws the bar as a floating strip, pulled in from the screen edges.
  public var inset: Bool

  public init(
    kind: BarStyleKind = .none,
    light: BarColors = BarStyle.defaultLight,
    dark: BarColors = BarStyle.defaultDark,
    borderWidth: Double = 0,
    shadow: Bool = false,
    cornerRadius: Double = 0,
    inset: Bool = false
  ) {
    self.kind = kind
    self.light = light
    self.dark = dark
    self.borderWidth = borderWidth
    self.shadow = shadow
    self.cornerRadius = cornerRadius
    self.inset = inset
  }

  public static let defaultLight = BarColors(
    tint: RGBA(red: 0.93, green: 0.94, blue: 0.97, alpha: 0.85),
    secondary: RGBA(red: 0.80, green: 0.86, blue: 0.98, alpha: 0.85),
    border: RGBA(red: 0, green: 0, blue: 0, alpha: 0.25)
  )
  public static let defaultDark = BarColors(
    tint: RGBA(red: 0.12, green: 0.13, blue: 0.17, alpha: 0.85),
    secondary: RGBA(red: 0.20, green: 0.16, blue: 0.34, alpha: 0.85),
    border: RGBA(red: 1, green: 1, blue: 1, alpha: 0.3)
  )

  public func colors(dark isDark: Bool) -> BarColors { isDark ? dark : light }
}

/// One thing the overlay draws.
public struct StyleShape: Equatable, Sendable {
  public enum Fill: Equatable, Sendable {
    case none
    case solid(RGBA)
    case gradient(RGBA, RGBA)
    case glass(RGBA)
  }

  public var rect: CGRect
  public var cornerRadius: CGFloat
  public var fill: Fill
  public var stroke: RGBA?
  public var strokeWidth: CGFloat
  public var shadow: Bool
}

public enum BarStyleGeometry {
  static let insetMargin = CGSize(width: 6, height: 3)
  static let pillPadding = CGSize(width: 3, height: 4)

  /// What to draw for `style` in a bar of `barSize` (the overlay's own coordinate space).
  /// `itemFrames` are the status items' frames in that space; only the pills style needs them.
  public static func shapes(
    for style: BarStyle,
    barSize: CGSize,
    itemFrames: [CGRect],
    dark: Bool
  ) -> [StyleShape] {
    let colors = style.colors(dark: dark)
    let stroke = style.borderWidth > 0 ? colors.border : nil
    let bar = CGRect(origin: .zero, size: barSize)
    let body = style.inset ? bar.insetBy(dx: insetMargin.width, dy: insetMargin.height) : bar
    // A radius above half the height would fold the corners over each other.
    let radius = min(CGFloat(style.cornerRadius), body.height / 2)

    func whole(_ fill: StyleShape.Fill) -> [StyleShape] {
      [
        StyleShape(
          rect: body, cornerRadius: radius, fill: fill, stroke: stroke, strokeWidth: CGFloat(style.borderWidth),
          shadow: style.shadow)
      ]
    }

    switch style.kind {
    case .none:
      return []
    case .solid:
      return whole(.solid(colors.tint))
    case .gradient:
      return whole(.gradient(colors.tint, colors.secondary))
    case .glass:
      return whole(.glass(colors.tint))
    case .outline:
      // An outline with no width would draw nothing, so it always gets at least a hairline.
      return [
        StyleShape(
          rect: body, cornerRadius: radius, fill: .none, stroke: colors.border,
          strokeWidth: max(CGFloat(style.borderWidth), 1), shadow: style.shadow)
      ]
    case .pills:
      return itemFrames.filter { $0.width > 0 && bar.intersects($0) }.map { frame in
        let pill = CGRect(
          x: frame.minX - pillPadding.width,
          y: pillPadding.height,
          width: frame.width + pillPadding.width * 2,
          height: barSize.height - pillPadding.height * 2
        )
        return StyleShape(
          rect: pill, cornerRadius: pill.height / 2, fill: .solid(colors.tint), stroke: stroke,
          strokeWidth: CGFloat(style.borderWidth), shadow: style.shadow)
      }
    }
  }
}

public enum SpacingPreset: String, Codable, CaseIterable, Sendable {
  case standard
  case small
  case tiny

  public var title: String {
    switch self {
    case .standard: "Default"
    case .small: "Small"
    case .tiny: "Tiny"
    }
  }

  /// The values written to the system's status item defaults; `nil` removes the override.
  public var values: (spacing: Int, padding: Int)? {
    switch self {
    case .standard: nil
    case .small: (10, 8)
    case .tiny: (6, 4)
    }
  }

  public var hint: String {
    switch self {
    case .standard: "The system's own spacing."
    case .small: "Room for about two more items."
    case .tiny: "Room for about four more items."
    }
  }
}

/// A blank or labelled status item the user places between other items.
public struct SpacerItem: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var width: Double
  /// Text or emoji shown in the spacer.
  public var label: String
  /// An SF Symbol name shown before the label.
  public var symbol: String

  public init(id: UUID = UUID(), width: Double = 16, label: String = "", symbol: String = "") {
    self.id = id
    self.width = width
    self.label = label
    self.symbol = symbol
  }

  public var isBlank: Bool { label.isEmpty && symbol.isEmpty }
}

/// Several items gathered behind one icon; clicking it lists them.
public struct ItemGroup: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var symbol: String
  public var members: [MenuItemID]

  public init(id: UUID = UUID(), name: String, symbol: String = "square.grid.2x2", members: [MenuItemID] = []) {
    self.id = id
    self.name = name
    self.symbol = symbol
    self.members = members
  }
}
