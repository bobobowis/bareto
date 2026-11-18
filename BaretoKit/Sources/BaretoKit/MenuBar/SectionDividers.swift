import AppKit

@MainActor
public protocol SectionDividing: AnyObject {
  func apply(_ state: RevealState)
  /// While arranging, everything that belongs to a section boundary is in the bar at its resting
  /// size, so items can be placed on the correct side of it.
  func setArranging(_ arranging: Bool)
}

public final class FakeSectionDividers: SectionDividing {
  public private(set) var applied: [RevealState] = []

  public init() {}

  public private(set) var isArranging = false

  public func apply(_ state: RevealState) { applied.append(state) }
  public func setArranging(_ arranging: Bool) { isArranging = arranging }
}

/// The status items that mark where the hidden and always-hidden sections begin, and keep
/// those sections out of the bar.
///
/// macOS 14–26: widening a divider far past the screen pushes everything left of it off-screen.
///
/// macOS 27 (measured on 27.2): the system overflows items leftmost first until the rest fit,
/// and one item may not be wider than half a display. A single divider is therefore not enough
/// on a wide display, so each divider has fillers on its left that widen with it. Too much
/// width is harmless: the surplus fillers overflow themselves.
@MainActor
public final class StatusItemDividers: SectionDividing {
  private let hidden: NSStatusItem
  private let alwaysHidden: NSStatusItem
  private var hiddenFillers: [NSStatusItem] = []
  private var alwaysHiddenFillers: [NSStatusItem] = []
  public let strategy: HidingStrategy
  private let displayWidths: () -> [CGFloat]
  private var ramps: [ObjectIdentifier: Task<Void, Never>] = [:]
  public private(set) var state = RevealState.collapsed
  /// Whether each hidden section currently holds any items.
  public var sectionsInUse: () -> (hidden: Bool, alwaysHidden: Bool) = { (true, true) }
  /// How long the last reveal took to hand its new lengths to the system, in milliseconds.
  public private(set) var lastRevealMilliseconds: Double?

  public init(
    strategy: HidingStrategy,
    displayWidths: @escaping () -> [CGFloat] = { NSScreen.screens.map(\.frame.width) }
  ) {
    self.strategy = strategy
    self.displayWidths = displayWidths
    // Created right to left: each new status item appears at the left end of the bar.
    hidden = Self.makeItem(id: BaretoItems.hiddenDivider, symbol: "chevron.compact.left", label: "Hidden items")
    let fillerCount = DividerLengthPlanner.fillerCount(strategy: strategy, displayWidths: displayWidths())
    hiddenFillers = (1...max(fillerCount, 1)).prefix(fillerCount).map { Self.makeFiller(group: "hidden", index: $0) }
    alwaysHidden = Self.makeItem(
      id: BaretoItems.alwaysHiddenDivider,
      symbol: "chevron.compact.left",
      label: "Always-hidden items"
    )
    alwaysHidden.button?.alphaValue = Self.alwaysHiddenAlpha
    alwaysHiddenFillers = (1...max(fillerCount, 1)).prefix(fillerCount).map {
      Self.makeFiller(group: "alwaysHidden", index: $0)
    }
  }

  private static let alwaysHiddenAlpha: CGFloat = 0.5

  private static func makeItem(id: MenuItemID, symbol: String, label: String) -> NSStatusItem {
    let item = NSStatusBar.system.statusItem(withLength: DividerLengthPlanner.revealedLength)
    item.autosaveName = "\(id.bundleID).\(id.key)"
    item.behavior = []
    if let button = item.button {
      button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
      button.image?.isTemplate = true
      button.imagePosition = .imageOnly
      button.setAccessibilityIdentifier(id.key)
      button.toolTip = "\(label) sit to the left of this marker. Hold ⌘ and drag to rearrange."
    }
    return item
  }

  private static func makeFiller(group: String, index: Int) -> NSStatusItem {
    let item = NSStatusBar.system.statusItem(withLength: DividerLengthPlanner.fillerRestLength)
    let key = "filler.\(group).\(index)"
    item.autosaveName = "\(BaretoItems.bundleID).\(key)"
    item.behavior = []
    item.button?.setAccessibilityIdentifier(key)
    item.button?.setAccessibilityLabel("Bareto spacing")
    return item
  }

  public var lengths: (hidden: CGFloat, alwaysHidden: CGFloat) { (hidden.length, alwaysHidden.length) }
  public var fillerLengths: [CGFloat] { (hiddenFillers + alwaysHiddenFillers).map(\.length) }

  /// Off, the markers and fillers are out of the bar altogether and nothing is ever hidden.
  public var isEnabled = true {
    didSet {
      guard isEnabled != oldValue else { return }
      if isEnabled {
        hidden.isVisible = true
        alwaysHidden.isVisible = true
        apply(state)
      } else {
        ramps.values.forEach { $0.cancel() }
        ramps = [:]
        for item in [hidden, alwaysHidden] + hiddenFillers + alwaysHiddenFillers {
          item.length = DividerLengthPlanner.revealedLength
          item.isVisible = false
        }
      }
    }
  }

  public func apply(_ state: RevealState) {
    guard isEnabled else {
      self.state = state
      return
    }
    let isReveal = state.hiddenShown && !self.state.hiddenShown
    let started = DispatchTime.now().uptimeNanoseconds
    defer {
      if isReveal {
        lastRevealMilliseconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
      }
    }
    self.state = state
    // An empty section needs no hiding; widening for it would only put the system's overflow
    // chevron in the bar with nothing behind it.
    let content = sectionsInUse()
    // The always-hidden group stays wide whenever its section is not on view, also while the
    // hidden group covers it. Were it widened only when the hidden section is revealed, the
    // always-hidden items would be in the bar for the second it takes to widen.
    let widening =
      shrinkOrPlan(alwaysHidden, alwaysHiddenFillers, collapsed: !state.alwaysHiddenShown && content.alwaysHidden)
      + shrinkOrPlan(hidden, hiddenFillers, collapsed: !state.hiddenShown && (content.hidden || content.alwaysHidden))
    growth?.cancel()
    growth = nil
    guard !widening.isEmpty else { return }
    guard strategy == .overflow else {
      for (member, steps) in widening { member.length = steps.last ?? member.length }
      return
    }
    let pause = stepMilliseconds
    // One member after another, one step per frame: macOS 27 drops an item outright when the
    // bar grows faster than about 40 pt per frame (measured: 40 pt every 4 ms and single jumps
    // both make it discard Bareto's items instead of overflowing their neighbours).
    growth = Task {
      for (member, steps) in widening {
        for step in steps {
          guard !Task.isCancelled else { return }
          member.length = step
          try? await Task.sleep(for: .milliseconds(pause))
        }
      }
    }
  }

  private var growth: Task<Void, Never>?

  /// Position of an item in the fixed list of boundary items; it decides the item's own lengths.
  private func ordinal(of item: NSStatusItem) -> Int {
    if item === hidden { return 0 }
    if item === alwaysHidden { return 1 }
    if let index = hiddenFillers.firstIndex(where: { $0 === item }) { return 2 + index * 2 }
    if let index = alwaysHiddenFillers.firstIndex(where: { $0 === item }) { return 3 + index * 2 }
    return 0
  }

  private func restLength(of item: NSStatusItem) -> CGFloat {
    guard strategy == .overflow else { return DividerLengthPlanner.revealedLength }
    let isFiller = item !== hidden && item !== alwaysHidden
    return DividerLengthPlanner.restLength(
      ordinal: isFiller ? ordinal(of: item) - 2 : ordinal(of: item) * 2, isFiller: isFiller)
  }

  private func wideLength(of item: NSStatusItem) -> CGFloat {
    let cap = DividerLengthPlanner.collapsedLength(strategy: strategy, displayWidths: displayWidths())
    return strategy == .overflow ? DividerLengthPlanner.wideLength(ordinal: ordinal(of: item), cap: cap) : cap
  }

  /// The key of the boundary item whose slot is `width` points wide right now, if any.
  public func key(forSlotWidth width: CGFloat) -> String? {
    let all = [hidden, alwaysHidden] + hiddenFillers + alwaysHiddenFillers
    let match = all.first { $0.isVisible && abs($0.length + DividerLengthPlanner.overflowChrome - width) < 0.5 }
    return match?.button?.accessibilityIdentifier()
  }

  /// Narrows a group at once, or returns the steps that widen it (the caller runs them in order).
  private func shrinkOrPlan(
    _ divider: NSStatusItem,
    _ fillers: [NSStatusItem],
    collapsed: Bool
  ) -> [(NSStatusItem, [CGFloat])] {
    let key = ObjectIdentifier(divider)
    ramps[key]?.cancel()
    ramps[key] = nil
    let members = [divider] + fillers
    let restingAlpha: CGFloat = divider === alwaysHidden ? Self.alwaysHiddenAlpha : 1

    guard collapsed else {
      let wasWide = divider.length > restLength(of: divider) + 8
      for member in members { member.length = restLength(of: member) }
      // A resting filler is taken out of the bar altogether, so it leaves no gap. The system
      // keeps its place for when it comes back.
      for filler in fillers { filler.isVisible = isArranging }
      guard wasWide else {
        divider.button?.alphaValue = restingAlpha
        return []
      }
      // The system slides the narrowed marker across the bar to its place; the glyph stays out
      // of sight until it has arrived.
      ramps[key] = Task { [weak divider] in
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled, let button = divider?.button else { return }
        button.alphaValue = restingAlpha
        // The bar only redraws an item when its content changes; alpha alone does not count.
        let image = button.image
        button.image = nil
        button.image = image
        button.needsDisplay = true
      }
      return []
    }

    // The glyph is faded out rather than hidden: a hidden button drops out of the accessibility
    // tree on the display that owns the menu bar.
    divider.button?.alphaValue = 0
    for filler in fillers { filler.isVisible = true }
    return members.compactMap { member in
      let target = wideLength(of: member)
      guard abs(member.length - target) > 0.5 else { return nil }
      return (
        member,
        DividerLengthPlanner.steps(from: member.length, to: target, strategy: strategy, step: growthStep)
      )
    }
  }

  /// How a group widens: points per step and the pause between steps.
  public var growthStep = DividerLengthPlanner.overflowGrowthStep
  public var stepMilliseconds = 16

  public private(set) var isArranging = false

  public func setArranging(_ arranging: Bool) {
    guard arranging != isArranging else { return }
    isArranging = arranging
    apply(state)
  }

  /// Display changes move the overflow limit, so collapsed dividers are sized again.
  public func displaysChanged() {
    let needed = DividerLengthPlanner.fillerCount(strategy: strategy, displayWidths: displayWidths())
    // New fillers appear at the far left, outside their group; they still add width, which is
    // all a filler is for. They take their proper place at the next launch.
    while hiddenFillers.count < needed {
      hiddenFillers.append(Self.makeFiller(group: "hidden", index: hiddenFillers.count + 1))
    }
    while alwaysHiddenFillers.count < needed {
      alwaysHiddenFillers.append(Self.makeFiller(group: "alwaysHidden", index: alwaysHiddenFillers.count + 1))
    }
    apply(state)
  }

  /// Sets raw lengths, bypassing the reveal state. Only for measuring how the system reacts.
  public func setLengthsForVerification(hidden: CGFloat?, alwaysHidden: CGFloat?, fillers: CGFloat?) {
    if let hidden { setLength(hidden, of: self.hidden) }
    if let alwaysHidden { setLength(alwaysHidden, of: self.alwaysHidden) }
    if let fillers { (hiddenFillers + alwaysHiddenFillers).forEach { setLength(fillers, of: $0) } }
  }

  public func setFillersVisibleForVerification(_ visible: Bool) {
    (hiddenFillers + alwaysHiddenFillers).forEach { $0.isVisible = visible }
  }

  private func setLength(_ target: CGFloat, of item: NSStatusItem) {
    let key = ObjectIdentifier(item)
    ramps[key]?.cancel()
    ramps[key] = nil
    // The glyph is faded out rather than hidden: a hidden button drops out of the accessibility
    // tree, and the item could then no longer be told apart from Bareto's other items.
    let isMarker = item === hidden || item === alwaysHidden
    let restingAlpha: CGFloat = item === alwaysHidden ? Self.alwaysHiddenAlpha : 1
    if isMarker { item.button?.alphaValue = target > DividerLengthPlanner.revealedLength + 8 ? 0 : restingAlpha }
    let steps = DividerLengthPlanner.steps(from: item.length, to: target, strategy: strategy, step: growthStep)
    guard steps.count > 1 else {
      item.length = target
      return
    }
    let stepMilliseconds = stepMilliseconds
    ramps[key] = Task { [weak item] in
      for step in steps {
        guard !Task.isCancelled, let item else { return }
        item.length = step
        // One step per frame: macOS 27 only displaces neighbours when the growth is gradual.
        try? await Task.sleep(for: .milliseconds(stepMilliseconds))
      }
    }
  }
}
