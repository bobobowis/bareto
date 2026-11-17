import CoreGraphics
import Testing

@testable import BaretoKit

private let agentPID: Int32 = 100

private func slot(x: CGFloat, owner: Int32, identifier: String? = nil, label: String? = nil) -> AXSnapshot {
  let frame = CGRect(x: x, y: 0, width: 30, height: 24)
  return AXSnapshot(
    role: "AXGroup",
    frame: frame,
    pid: agentPID,
    children: [AXSnapshot(role: "AXMenuBarItem", identifier: identifier, label: label, frame: frame, pid: owner)]
  )
}

private func agentTree(windows: [(frame: CGRect, slots: [AXSnapshot])]) -> AXSnapshot {
  AXSnapshot(
    role: "AXApplication",
    pid: agentPID,
    children: windows.map { AXSnapshot(role: "AXWindow", frame: $0.frame, pid: agentPID, children: $0.slots) }
  )
}

private let knownApps = [
  RunningAppInfo(pid: agentPID, bundleID: MenuBarTreeParser.agentBundleID, name: "MenuBarAgent"),
  RunningAppInfo(pid: 200, bundleID: "com.example.sync", name: "Sync"),
  RunningAppInfo(pid: 300, bundleID: BaretoItems.bundleID, name: "Bareto"),
]

private func lookup(_ pid: Int32) -> RunningAppInfo? { knownApps.first { $0.pid == pid } }

@Suite struct MenuBarTreeParserTests {
  @Test func agentSlotsBecomeItemsOwnedByTheirCreator() {
    let tree = agentTree(windows: [
      (CGRect(x: 0, y: 0, width: 1512, height: 33), [slot(x: 1400, owner: 200, label: "Sync Status")])
    ])
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup)
    #expect(bars.count == 1)
    let item = try! #require(bars[0].items.first)
    #expect(item.bundleID == "com.example.sync")
    #expect(item.ownerName == "Sync")
    #expect(item.label == "Sync Status")
    #expect(item.frame.minX == 1400)
    #expect(item.path == [0, 0, 0])
  }

  @Test func itemsAreOrderedLeftToRightRegardlessOfTreeOrder() {
    let tree = agentTree(windows: [
      (
        CGRect(x: 0, y: 0, width: 1512, height: 33),
        [
          slot(x: 1400, owner: 200, identifier: "right"), slot(x: 1000, owner: 200, identifier: "left"),
          slot(x: 1200, owner: 300, identifier: BaretoItems.hiddenDivider.key),
        ]
      )
    ])
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup)
    #expect(bars[0].items.map(\.identifier) == ["left", BaretoItems.hiddenDivider.key, "right"])
  }

  @Test func oneBarPerDisplayWindow() {
    let tree = agentTree(windows: [
      (CGRect(x: 0, y: 0, width: 1512, height: 33), [slot(x: 1400, owner: 200)]),
      (CGRect(x: -538, y: -1440, width: 2560, height: 30), [slot(x: 1900, owner: 200)]),
    ])
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup)
    #expect(bars.map(\.frame.width) == [1512, 2560])
    #expect(bars.allSatisfy { $0.items.count == 1 })
  }

  @Test func agentChromeIsNotAnItemButSystemExtrasAre() {
    let chrome = AXSnapshot(role: "AXButton", frame: CGRect(x: 900, y: 0, width: 20, height: 24), pid: agentPID)
    let clock = AXSnapshot(
      role: "AXMenuBarItem",
      identifier: "com.apple.menuextra.clock",
      frame: CGRect(x: 1450, y: 0, width: 60, height: 24),
      pid: agentPID
    )
    let tree = agentTree(windows: [(CGRect(x: 0, y: 0, width: 1512, height: 33), [chrome, clock])])
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup)
    #expect(bars[0].items.map(\.identifier) == ["com.apple.menuextra.clock"])
  }

  @Test func slotsOutsideTheBarAreMarkedOffScreen() {
    let tree = agentTree(windows: [
      (CGRect(x: 0, y: 0, width: 1512, height: 33), [slot(x: -400, owner: 200), slot(x: 1400, owner: 200)])
    ])
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup)
    #expect(bars[0].items.map(\.isOnScreen) == [false, true])
  }

  @Test func unknownOwnerStillYieldsAnItem() {
    let tree = agentTree(windows: [(CGRect(x: 0, y: 0, width: 1512, height: 33), [slot(x: 1400, owner: 999)])])
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup)
    #expect(bars[0].items.first?.bundleID == "process.999")
  }

  @Test func extrasMenuBarsAreMergedAndSorted() {
    let sync = AXSnapshot(
      role: "AXMenuBar",
      pid: 200,
      children: [
        AXSnapshot(label: "Sync", frame: CGRect(x: 1300, y: 0, width: 24, height: 24), pid: 200),
        AXSnapshot(label: "Pushed away", frame: CGRect(x: -9000, y: 0, width: 24, height: 24), pid: 200),
      ]
    )
    let bareto = AXSnapshot(
      role: "AXMenuBar",
      pid: 300,
      children: [
        AXSnapshot(identifier: BaretoItems.appIcon.key, frame: CGRect(x: 1200, y: 0, width: 24, height: 24), pid: 300)
      ]
    )
    let items = MenuBarTreeParser.parseExtras([(knownApps[1], sync), (knownApps[2], bareto)])
    #expect(items.map(\.frame.minX) == [-9000, 1200, 1300])
    #expect(items.map(\.isOnScreen) == [false, true, true])
    #expect(items.map(\.bundleID) == ["com.example.sync", BaretoItems.bundleID, "com.example.sync"])
  }
}

@MainActor
@Suite struct MenuBarItemStoreTests {
  @Test func overflowStrategyReadsTheAgentAndResolvesSections() {
    let accessibility = FakeAccessibility()
    accessibility.trees[agentPID] = [
      .application: agentTree(windows: [
        (
          CGRect(x: 0, y: 0, width: 1512, height: 33),
          [
            slot(x: 1000, owner: 200, identifier: "tucked"),
            slot(x: 1100, owner: 300, identifier: BaretoItems.hiddenDivider.key),
            slot(x: 1200, owner: 200, identifier: "visible"),
            slot(x: 1300, owner: 300, identifier: BaretoItems.appIcon.key),
          ]
        )
      ])
    ]
    let store = MenuBarItemStore(
      accessibility: accessibility,
      apps: FakeRunningApps(knownApps),
      strategy: .overflow,
      mainDisplayFrame: { CGRect(x: 0, y: 0, width: 1512, height: 982) }
    )
    store.refresh()
    #expect(store.items.count == 4)
    #expect(store.sections.hidden.map(\.id.key) == ["tucked"])
    #expect(store.sections.shown.map(\.id.key) == ["visible", BaretoItems.appIcon.key])
    #expect(store.lastRefresh != nil)
  }

  @Test func mainDisplayBarIsPreferred() {
    let accessibility = FakeAccessibility()
    accessibility.trees[agentPID] = [
      .application: agentTree(windows: [
        (CGRect(x: -538, y: -1440, width: 2560, height: 30), [slot(x: 1900, owner: 200, identifier: "external")]),
        (CGRect(x: 0, y: 0, width: 1512, height: 33), [slot(x: 1400, owner: 200, identifier: "builtin")]),
      ])
    ]
    let store = MenuBarItemStore(
      accessibility: accessibility,
      apps: FakeRunningApps(knownApps),
      strategy: .overflow,
      mainDisplayFrame: { CGRect(x: 0, y: 0, width: 1512, height: 982) }
    )
    store.refresh()
    #expect(store.items.map(\.id.key) == ["builtin"])
    #expect(store.bars.count == 2)
  }

  @Test func pushOffScreenStrategyReadsEachAppsExtras() {
    let accessibility = FakeAccessibility()
    accessibility.trees[200] = [
      .extrasMenuBar: AXSnapshot(
        pid: 200,
        children: [AXSnapshot(label: "Sync", frame: CGRect(x: 1300, y: 0, width: 24, height: 24), pid: 200)]
      )
    ]
    let store = MenuBarItemStore(
      accessibility: accessibility,
      apps: FakeRunningApps(knownApps),
      strategy: .pushOffScreen,
      mainDisplayFrame: { CGRect(x: 0, y: 0, width: 1512, height: 982) }
    )
    store.refresh()
    #expect(store.items.map(\.title) == ["Sync"])
    #expect(store.sections.shown.count == 1)
  }

  @Test func withoutPermissionTheStoreIsEmptyNotBroken() {
    let store = MenuBarItemStore(
      accessibility: FakeAccessibility(),
      apps: FakeRunningApps(knownApps),
      strategy: .overflow,
      mainDisplayFrame: { .zero }
    )
    store.refresh()
    #expect(store.items.isEmpty)
    #expect(store.sections == SectionResolver.Result())
  }
}
