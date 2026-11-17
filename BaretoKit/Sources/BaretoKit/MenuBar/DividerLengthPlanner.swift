import CoreGraphics

/// How the hidden sections are kept out of the bar.
public enum HidingStrategy: String, Sendable, Codable {
  /// macOS 14–26: a status item far wider than the screen pushes everything left of it off-screen.
  case pushOffScreen
  /// macOS 27+: `MenuBarAgent` draws the whole bar and drops any item that reaches half the
  /// display width, so the divider is widened only until the items left of it no longer fit and
  /// the system moves them into its own overflow chevron.
  case overflow

  public static func forSystem(majorVersion: Int) -> HidingStrategy {
    majorVersion >= 27 ? .overflow : .pushOffScreen
  }
}

public enum DividerLengthPlanner {
  /// Width of a divider while its section is revealed: just enough for the chevron glyph.
  public static let revealedLength: CGFloat = 12
  public static let pushOffScreenLength: CGFloat = 10_000
  /// macOS 27 adds this much chrome to a status item before comparing it with half the display.
  public static let overflowChrome: CGFloat = 16
  /// macOS 27 only displaces neighbours when a divider grows gradually: steps of 10–40 pt
  /// work, 100 pt steps do not. Shrinking needs no ramp.
  public static let overflowGrowthStep: CGFloat = 40

  /// The widest a single status item may be on macOS 27 before the system discards it. One length
  /// applies on every display while the limit is per display, so the narrowest display decides.
  public static func overflowCap(displayWidths: [CGFloat]) -> CGFloat {
    guard let narrowest = displayWidths.min(), narrowest > 0 else { return revealedLength }
    return max(revealedLength, (narrowest / 2).rounded(.down) - overflowChrome)
  }

  public static func collapsedLength(strategy: HidingStrategy, displayWidths: [CGFloat]) -> CGFloat {
    switch strategy {
    case .pushOffScreen: pushOffScreenLength
    case .overflow: overflowCap(displayWidths: displayWidths)
    }
  }

  /// The lengths to step through when moving a divider from `current` to `target`.
  public static func steps(from current: CGFloat, to target: CGFloat, strategy: HidingStrategy) -> [CGFloat] {
    guard strategy == .overflow, target > current else { return [target] }
    var steps: [CGFloat] = []
    var length = current + overflowGrowthStep
    while length < target {
      steps.append(length)
      length += overflowGrowthStep
    }
    steps.append(target)
    return steps
  }

  /// How many extra full-width fillers a display needs so that everything left of the divider
  /// overflows. On wide displays the room between the app menus and the shown items can exceed
  /// what one capped divider covers.
  public static func fillersNeeded(room: CGFloat, cap: CGFloat) -> Int {
    guard cap > 0, room > cap else { return 0 }
    return Int(((room - cap) / (cap + overflowChrome)).rounded(.up))
  }
}
