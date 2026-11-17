import CoreGraphics

/// One display's menu bar as read from the system.
public struct DisplayBar: Equatable, Sendable {
  public var frame: CGRect
  /// Leftmost first.
  public var items: [RawMenuItem]

  public init(frame: CGRect, items: [RawMenuItem]) {
    self.frame = frame
    self.items = items
  }
}

/// Turns accessibility snapshots into menu bar items.
public enum MenuBarTreeParser {
  public static let agentBundleID = "com.apple.MenuBarAgent"
  static let systemExtraPrefix = "com.apple.menuextra"

  /// macOS 27+: `MenuBarAgent` exposes one window per display with one slot per status item.
  /// A slot's content element belongs to the process that created the item, which is how an
  /// item is told apart from the agent's own chrome. Apple's own extras are recognized by
  /// their `com.apple.menuextra.*` identifiers instead.
  public static func parseAgent(
    tree: AXSnapshot,
    agentPID: Int32,
    appInfo: (Int32) -> RunningAppInfo?
  ) -> [DisplayBar] {
    var bars: [DisplayBar] = []
    for (index, window) in tree.children.enumerated() {
      guard let windowFrame = window.frame, windowFrame.width > 0 else { continue }
      var items: [RawMenuItem] = []
      collect(
        node: window,
        path: [index],
        inheritedFrame: windowFrame,
        agentPID: agentPID,
        appInfo: appInfo,
        barFrame: windowFrame,
        into: &items
      )
      items.sort { $0.frame.minX < $1.frame.minX }
      bars.append(DisplayBar(frame: windowFrame, items: items))
    }
    return bars
  }

  private static func collect(
    node: AXSnapshot,
    path: [Int],
    inheritedFrame: CGRect,
    agentPID: Int32,
    appInfo: (Int32) -> RunningAppInfo?,
    barFrame: CGRect,
    into items: inout [RawMenuItem]
  ) {
    for (index, child) in node.children.enumerated() {
      let childPath = path + [index]
      // A slot is drawn by the agent, so its own frame is the reliable one.
      let frame = child.frame ?? inheritedFrame
      let isForeign = child.pid != agentPID && child.pid != 0
      let isSystemExtra = child.identifier?.hasPrefix(systemExtraPrefix) ?? false
      if isForeign || isSystemExtra {
        let owner =
          appInfo(child.pid)
          ?? RunningAppInfo(pid: child.pid, bundleID: "process.\(child.pid)", name: "pid \(child.pid)")
        let slotFrame = node.pid == agentPID && node.frame != nil && isForeign ? node.frame ?? frame : frame
        items.append(
          RawMenuItem(
            bundleID: owner.bundleID,
            ownerName: owner.name,
            pid: child.pid,
            identifier: child.identifier ?? firstDescendantValue(of: child, \.identifier),
            title: child.title ?? firstDescendantValue(of: child, \.title),
            label: child.label ?? firstDescendantValue(of: child, \.label),
            frame: slotFrame,
            path: childPath,
            isOnScreen: slotFrame.width > 0 && barFrame.intersects(slotFrame)
          )
        )
      } else {
        collect(
          node: child,
          path: childPath,
          inheritedFrame: frame,
          agentPID: agentPID,
          appInfo: appInfo,
          barFrame: barFrame,
          into: &items
        )
      }
    }
  }

  private static func firstDescendantValue(of node: AXSnapshot, _ keyPath: KeyPath<AXSnapshot, String?>) -> String? {
    for child in node.children {
      if let value = child[keyPath: keyPath] { return value }
      if let value = firstDescendantValue(of: child, keyPath) { return value }
    }
    return nil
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
