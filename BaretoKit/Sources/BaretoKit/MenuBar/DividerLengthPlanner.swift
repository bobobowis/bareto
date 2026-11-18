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
  public static func steps(
    from current: CGFloat,
    to target: CGFloat,
    strategy: HidingStrategy,
    step: CGFloat = overflowGrowthStep
  ) -> [CGFloat] {
    guard strategy == .overflow, target > current, step > 0 else { return [target] }
    var steps: [CGFloat] = []
    var length = current + step
    while length < target {
      steps.append(length)
      length += step
    }
    steps.append(target)
    return steps
  }

  /// Width of a filler while its section is revealed.
  public static let fillerRestLength: CGFloat = 1

  /// Every boundary item gets a length of its own, a point apart, both at rest and when wide.
  /// Only the display that owns the menu bar exposes an item's button; everywhere else Bareto
  /// tells its own items apart by how wide their slots are.
  public static func restLength(ordinal: Int, isFiller: Bool) -> CGFloat {
    (isFiller ? fillerRestLength : revealedLength) + CGFloat(ordinal)
  }

  public static func wideLength(ordinal: Int, cap: CGFloat) -> CGFloat { max(revealedLength, cap - CGFloat(ordinal)) }

  /// How many fillers each divider needs so that the group is wider than the widest display,
  /// whatever the front app's menus leave free. Surplus width overflows by itself.
  public static func fillerCount(strategy: HidingStrategy, displayWidths: [CGFloat]) -> Int {
    guard strategy == .overflow, let widest = displayWidths.max(), widest > 0 else { return 0 }
    let slot = overflowCap(displayWidths: displayWidths) + overflowChrome
    return max(0, Int((widest / slot).rounded(.up)) - 1)
  }
}
