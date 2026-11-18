import CoreGraphics

@testable import BaretoKit

/// A fake menu bar: holds an item order and exposes it as a `MenuBarAgent` accessibility tree.
@MainActor
final class SimulatedBar {
  static let agentPID: Int32 = 100
  static let appPID: Int32 = 200
  static let baretoPID: Int32 = 300
  static let appBundle = "com.example"
  static let barFrame = CGRect(x: 0, y: 0, width: 1512, height: 33)

  let accessibility = FakeAccessibility()
  let apps = FakeRunningApps([
    RunningAppInfo(pid: agentPID, bundleID: MenuBarTreeParser.agentBundleID, name: "MenuBarAgent"),
    RunningAppInfo(pid: appPID, bundleID: appBundle, name: "Example"),
    RunningAppInfo(pid: baretoPID, bundleID: BaretoItems.bundleID, name: "Bareto"),
  ])
  private let order: [MenuItemID]
  private let itemWidth: CGFloat = 30

  init(_ order: [MenuItemID]) {
    self.order = order
    rebuild()
  }

  nonisolated static func id(_ key: String) -> MenuItemID { MenuItemID(bundleID: "com.example", key: key) }

  func makeStore() -> MenuBarItemStore {
    MenuBarItemStore(
      accessibility: accessibility,
      apps: apps,
      source: .agent,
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
}
