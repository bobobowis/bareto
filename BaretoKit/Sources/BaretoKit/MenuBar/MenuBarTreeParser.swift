import CoreGraphics

/// One display's menu bar as read from the system.
public struct DisplayBar: Equatable, Sendable {
  public var frame: CGRect
  /// Leftmost first.
  public var items: [RawMenuItem]
  /// Frame of the system's `«` button, present only while this display has overflowed items.
  public var overflowIndicator: CGRect?

  public init(frame: CGRect, items: [RawMenuItem], overflowIndicator: CGRect? = nil) {
    self.frame = frame
    self.items = items
    self.overflowIndicator = overflowIndicator
  }
}

/// Turns accessibility snapshots into menu bar items.
public enum MenuBarTreeParser {
  public static let agentBundleID = "com.apple.MenuBarAgent"
  static let systemExtraPrefix = "com.apple.menuextra"

  static let overflowIndicatorID = "menu-bar-overflow-indicator"
  static let minimumBarWidth: CGFloat = 400

  /// macOS 27+: `MenuBarAgent` exposes one window per display with one slot per status item.
  /// What sits inside a slot varies (measured on 27.2):
  ///
  /// - the item's own button, owned by the app that created it: identity comes straight from it;
  /// - the owning *application* element (or an element with no role when the app does not answer),
  ///   which says whose item it is but not which one. Those are matched against the app's
  ///   `AXExtrasMenuBar`, passed in through `extras`;
  /// - a hosting view owned by the agent: one of Apple's own extras, named by the agent's
  ///   separate "Menu Extras" bar in the same left-to-right order.
  ///
  /// Items the system has overflowed stay in the tree, stacked under the `«` indicator.
  public static func parseAgent(
    tree: AXSnapshot,
    agentPID: Int32,
    appInfo: (Int32) -> RunningAppInfo?,
    extras: (Int32) -> AXSnapshot? = { _ in nil },
    ownKey: (CGFloat) -> String? = { _ in nil }
  ) -> [DisplayBar] {
    let systemExtras = tree.children
      .filter { $0.role == "AXMenuBar" }
      .flatMap { descendants(of: $0) }
      .filter { $0.identifier?.hasPrefix(systemExtraPrefix) ?? false }
      .sorted { ($0.frame?.minX ?? 0) < ($1.frame?.minX ?? 0) }
    var extrasCache: [Int32: [AXSnapshot]] = [:]
    func candidates(for pid: Int32) -> [AXSnapshot] {
      if let cached = extrasCache[pid] { return cached }
      let found = extras(pid)?.children ?? []
      extrasCache[pid] = found
      return found
    }

    var bars: [DisplayBar] = []
    /// Per bar: the slots whose content said whose item it is but not which one.
    var guessed: [Set<[Int]>] = []
    for (windowIndex, window) in tree.children.enumerated() {
      // A narrow window is not a display's bar: the agent makes one for an item being dragged.
      guard window.role != "AXMenuBar", let barFrame = window.frame, barFrame.width >= minimumBarWidth
      else { continue }
      let indicator = window.children.first { $0.identifier == overflowIndicatorID }?.frame
      var items: [RawMenuItem] = []
      var systemSlots: [(frame: CGRect, path: [Int])] = []
      var unresolved: [Int32: [(frame: CGRect, path: [Int])]] = [:]
      var resolved: [Int32: [AXSnapshot]] = [:]

      func onScreen(_ frame: CGRect) -> Bool {
        guard frame.width > 0, barFrame.intersects(frame) else { return false }
        if let indicator, frame.intersects(indicator) { return false }
        return true
      }
      func append(pid: Int32, source: AXSnapshot?, frame: CGRect, path: [Int], bundleID: String? = nil) {
        let owner =
          appInfo(pid) ?? RunningAppInfo(pid: pid, bundleID: "process.\(pid)", name: "pid \(pid)")
        items.append(
          RawMenuItem(
            bundleID: bundleID ?? owner.bundleID,
            ownerName: owner.name,
            pid: pid,
            identifier: source?.identifier,
            title: source?.title,
            label: source?.label,
            frame: frame,
            path: path,
            isOnScreen: onScreen(frame)
          )
        )
      }

      for (slotIndex, slot) in window.children.enumerated() {
        guard slot.identifier != overflowIndicatorID, let content = slot.children.first else {
          // Older shape: an item placed directly in the window.
          if slot.pid != agentPID, slot.pid != 0, let frame = slot.frame {
            append(pid: slot.pid, source: slot, frame: frame, path: [windowIndex, slotIndex])
          } else if slot.identifier?.hasPrefix(systemExtraPrefix) ?? false, let frame = slot.frame {
            append(pid: agentPID, source: slot, frame: frame, path: [windowIndex, slotIndex])
          }
          continue
        }
        // The slot is drawn by the agent, so its frame is the reliable one, and pressing the
        // slot works whatever is inside it.
        let frame = slot.frame ?? content.frame ?? .zero
        let path = [windowIndex, slotIndex]
        if content.pid == agentPID || content.pid == 0 {
          if content.identifier?.hasPrefix(systemExtraPrefix) ?? false {
            append(pid: agentPID, source: content, frame: frame, path: path)
          } else {
            systemSlots.append((frame, path))
          }
        } else if content.role == nil || content.role == "AXApplication" {
          // Bareto knows its own boundary items by their width, wherever they are shown.
          if appInfo(content.pid)?.bundleID == BaretoItems.bundleID, let key = ownKey(frame.width) {
            append(pid: content.pid, source: AXSnapshot(identifier: key), frame: frame, path: path)
          } else {
            unresolved[content.pid, default: []].append((frame, path))
          }
        } else {
          resolved[content.pid, default: []].append(content)
          append(pid: content.pid, source: content, frame: frame, path: path)
        }
      }

      for (slot, extra) in zip(systemSlots.sorted { $0.frame.minX < $1.frame.minX }, systemExtras) {
        append(pid: agentPID, source: extra, frame: slot.frame, path: slot.path)
      }
      for slot in systemSlots.dropFirst(systemExtras.count) {
        append(pid: agentPID, source: nil, frame: slot.frame, path: slot.path)
      }

      for (pid, slots) in unresolved {
        var remaining = candidates(for: pid)
        for known in resolved[pid] ?? [] {
          let match =
            remaining.firstIndex { $0.identifier != nil && $0.identifier == known.identifier }
            ?? closest(to: known.frame?.width ?? 0, in: remaining)
          if let match { remaining.remove(at: match) }
        }
        remaining.sort { ($0.frame?.minX ?? 0) < ($1.frame?.minX ?? 0) }
        let ordered = slots.sorted { $0.frame.minX < $1.frame.minX }
        if ordered.count == remaining.count {
          for (slot, extra) in zip(ordered, remaining) {
            append(pid: pid, source: extra, frame: slot.frame, path: slot.path)
          }
        } else {
          for slot in ordered {
            let match = closest(to: slot.frame.width, in: remaining)
            append(pid: pid, source: match.map { remaining.remove(at: $0) }, frame: slot.frame, path: slot.path)
          }
        }
      }

      // Overflowed items sit left of everything still in the bar.
      items.sort { ($0.isOnScreen ? 1 : 0, $0.frame.minX) < ($1.isOnScreen ? 1 : 0, $1.frame.minX) }
      bars.append(DisplayBar(frame: barFrame, items: items, overflowIndicator: indicator))
      guessed.append(Set(unresolved.values.flatMap { $0.map(\.path) }))
    }
    borrowNames(into: &bars, guessed: guessed)
    return bars
  }

  /// Only the display that currently owns the menu bar exposes the items' own buttons; on the
  /// others every slot holds just its app. All displays hold the same items in the same order,
  /// so a bar with unnamed slots takes the names from the bar that has the fewest of them,
  /// app by app, counting from the right (overflow removes items from the left).
  private static func borrowNames(into bars: inout [DisplayBar], guessed: [Set<[Int]>]) {
    guard bars.count > 1, let donorIndex = bars.indices.min(by: { guessed[$0].count < guessed[$1].count }) else {
      return
    }
    let donor = Dictionary(grouping: bars[donorIndex].items, by: \.pid)
    for index in bars.indices where index != donorIndex && !guessed[index].isEmpty {
      var fromRight: [Int32: Int] = [:]
      for position in bars[index].items.indices.reversed() {
        let item = bars[index].items[position]
        let offset = fromRight[item.pid, default: 0]
        fromRight[item.pid] = offset + 1
        guard guessed[index].contains(item.path), let names = donor[item.pid], offset < names.count else { continue }
        let source = names[names.count - 1 - offset]
        bars[index].items[position].identifier = source.identifier
        bars[index].items[position].title = source.title
        bars[index].items[position].label = source.label
      }
    }
  }

  private static func descendants(of node: AXSnapshot) -> [AXSnapshot] {
    node.children.flatMap { [$0] + descendants(of: $0) }
  }

  private static func closest(to width: CGFloat, in candidates: [AXSnapshot]) -> Int? {
    candidates.indices.min {
      abs((candidates[$0].frame?.width ?? 0) - width) < abs((candidates[$1].frame?.width ?? 0) - width)
    }
  }

  /// macOS 14–26: every app lists its own status items under `AXExtrasMenuBar`.
  public static func parseExtras(_ extras: [(app: RunningAppInfo, tree: AXSnapshot)]) -> [RawMenuItem] {
    var items: [RawMenuItem] = []
    for (app, tree) in extras {
      for (index, child) in tree.children.enumerated() {
        guard let frame = child.frame else { continue }
        items.append(
          RawMenuItem(
            bundleID: app.bundleID,
            ownerName: app.name,
            pid: app.pid,
            identifier: child.identifier,
            title: child.title,
            label: child.label,
            frame: frame,
            path: [index],
            // Items pushed off-screen by a wide divider keep a frame with a negative origin.
            isOnScreen: frame.width > 0 && frame.maxX > 0
          )
        )
      }
    }
    return items.sorted { $0.frame.minX < $1.frame.minX }
  }
}
