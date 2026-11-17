import AppKit

@MainActor
public protocol SectionDividing: AnyObject {
  func apply(_ state: RevealState)
}

public final class FakeSectionDividers: SectionDividing {
  public private(set) var applied: [RevealState] = []

  public init() {}

  public func apply(_ state: RevealState) { applied.append(state) }
}

/// The two status items that mark where the hidden and always-hidden sections begin.
/// Widening one hides everything to its left; narrowing it brings those items back.
@MainActor
public final class StatusItemDividers: SectionDividing {
  private let hidden: NSStatusItem
  private let alwaysHidden: NSStatusItem
  public let strategy: HidingStrategy
  private let displayWidths: () -> [CGFloat]
  private var ramps: [ObjectIdentifier: Task<Void, Never>] = [:]
  public private(set) var state = RevealState.collapsed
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
    alwaysHidden = Self.makeItem(
      id: BaretoItems.alwaysHiddenDivider,
      symbol: "chevron.compact.left",
      label: "Always-hidden items"
    )
    alwaysHidden.button?.alphaValue = 0.5
  }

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

  public var lengths: (hidden: CGFloat, alwaysHidden: CGFloat) { (hidden.length, alwaysHidden.length) }

  public func apply(_ state: RevealState) {
    let isReveal = state.hiddenShown && !self.state.hiddenShown
    let started = DispatchTime.now().uptimeNanoseconds
    defer {
      if isReveal {
        lastRevealMilliseconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
      }
    }
    self.state = state
    let collapsed = DividerLengthPlanner.collapsedLength(strategy: strategy, displayWidths: displayWidths())
    let revealed = DividerLengthPlanner.revealedLength
    // With everything collapsed the hidden divider alone covers both sections. The always-hidden
    // divider only widens when the hidden section is on view and its own section is not.
    setLength(state.hiddenShown ? revealed : collapsed, of: hidden)
    setLength(state.hiddenShown && !state.alwaysHiddenShown ? collapsed : revealed, of: alwaysHidden)
  }

  /// Display changes move the overflow limit, so collapsed dividers are sized again.
  public func displaysChanged() { apply(state) }

  private func setLength(_ target: CGFloat, of item: NSStatusItem) {
    let key = ObjectIdentifier(item)
    ramps[key]?.cancel()
    ramps[key] = nil
    item.button?.image?.isTemplate = true
    item.button?.isHidden = target > DividerLengthPlanner.revealedLength
    let steps = DividerLengthPlanner.steps(from: item.length, to: target, strategy: strategy)
    guard steps.count > 1 else {
      item.length = target
      return
    }
    ramps[key] = Task { [weak item] in
      for step in steps {
        guard !Task.isCancelled, let item else { return }
        item.length = step
        // One step per frame: macOS 27 only displaces neighbours when the growth is gradual.
        try? await Task.sleep(for: .milliseconds(16))
      }
    }
  }
}
