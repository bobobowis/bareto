import CoreGraphics

@testable import BaretoKit

/// A fake menu bar: holds an item order, exposes it as a `MenuBarAgent` accessibility tree and
/// reorders itself when a ⌘-drag is posted, the way the real bar does.
@MainActor
final class SimulatedBar {
  static let agentPID: Int32 = 100
  static let appPID: Int32 = 200
  static let baretoPID: Int32 = 300
  static let appBundle = "com.example"
  static let barFrame = CGRect(x: 0, y: 0, width: 1512, height: 33)

  let accessibility = FakeAccessibility()
  let pointer = FakePointerEvents()
  let apps = FakeRunningApps([
    RunningAppInfo(pid: agentPID, bundleID: MenuBarTreeParser.agentBundleID, name: "MenuBarAgent"),
    RunningAppInfo(pid: appPID, bundleID: appBundle, name: "Example"),
    RunningAppInfo(pid: baretoPID, bundleID: BaretoItems.bundleID, name: "Bareto"),
  ])
  private(set) var order: [MenuItemID]
  /// Items the simulated system refuses to move.
  var stuck: Set<MenuItemID> = []
  /// Number of drags to swallow before one takes effect, to exercise retries.
  var dragsToIgnore = 0
  private(set) var dragCount = 0
  private let itemWidth: CGFloat = 30

  init(_ order: [MenuItemID]) {
    self.order = order
    rebuild()
    pointer.onGestureEnd = { [weak self] start, end in self?.drag(from: start, to: end) }
  }

  nonisolated static func id(_ key: String) -> MenuItemID { MenuItemID(bundleID: "com.example", key: key) }

  func makeStore() -> MenuBarItemStore {
    MenuBarItemStore(
      accessibility: accessibility,
      apps: apps,
      strategy: .overflow,
      mainDisplayFrame: { CGRect(x: 0, y: 0, width: 1512, height: 982) }
    )
  }

  private func frame(at index: Int) -> CGRect {
    let right = Self.barFrame.maxX - CGFloat(order.count - index) * itemWidth
    return CGRect(x: right, y: 4, width: itemWidth, height: 24)
  }

  private func rebuild() {
    let slots = order.enumerated().map { index, id in
      let frame = frame(at: index)
      let owner = id.bundleID == BaretoItems.bundleID ? Self.baretoPID : Self.appPID
      return AXSnapshot(
        role: "AXGroup",
        frame: frame,
        pid: Self.agentPID,
        children: [AXSnapshot(role: "AXMenuBarItem", identifier: id.key, frame: frame, pid: owner)]
      )
    }
    accessibility.trees[Self.agentPID] = [
      .application: AXSnapshot(
        role: "AXApplication",
        pid: Self.agentPID,
        children: [AXSnapshot(role: "AXWindow", frame: Self.barFrame, pid: Self.agentPID, children: slots)]
      )
    ]
  }

  private func drag(from start: CGPoint, to end: CGPoint) {
    dragCount += 1
    if dragsToIgnore > 0 {
      dragsToIgnore -= 1
      return
    }
    guard let fromIndex = order.indices.first(where: { frame(at: $0).contains(start) }) else { return }
    let item = order[fromIndex]
    guard !stuck.contains(item) else { return }
    let frames = order.indices.map(frame(at:))
    var remaining = Array(zip(order, frames))
    remaining.remove(at: fromIndex)
    let insertion = remaining.firstIndex { $0.1.midX > end.x } ?? remaining.count
    var reordered = remaining.map(\.0)
    reordered.insert(item, at: insertion)
    order = reordered
    rebuild()
  }
}
