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
    #expect(item.path == [0, 0])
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

  @Test func aSlotHoldingItsOwnersApplicationIsNamedFromThatAppsExtras() {
    let appSlot = AXSnapshot(
      role: "AXGroup",
      frame: CGRect(x: 1000, y: 0, width: 756, height: 33),
      pid: agentPID,
      children: [AXSnapshot(role: "AXApplication", title: "Bareto", pid: 300)]
    )
    let tree = agentTree(windows: [
      (
        CGRect(x: 0, y: 0, width: 2560, height: 33),
        [appSlot, slot(x: 1800, owner: 300, identifier: BaretoItems.appIcon.key)]
      )
    ])
    let extras = AXSnapshot(
      role: "AXMenuBar",
      pid: 300,
      children: [
        AXSnapshot(identifier: BaretoItems.appIcon.key, frame: CGRect(x: 1800, y: 0, width: 30, height: 24), pid: 300),
        AXSnapshot(
          identifier: BaretoItems.hiddenDivider.key,
          frame: CGRect(x: 1007, y: 0, width: 742, height: 24),
          pid: 300
        ),
      ]
    )
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup) { pid in
      pid == 300 ? extras : nil
    }
    #expect(bars[0].items.map(\.identifier) == [BaretoItems.hiddenDivider.key, BaretoItems.appIcon.key])
    #expect(bars[0].items[0].path == [0, 0])
  }

  @Test func anAppThatDoesNotAnswerStillYieldsItsItemWithoutBorrowedNames() {
    let silent = AXSnapshot(
      role: "AXGroup",
      frame: CGRect(x: 1000, y: 0, width: 32, height: 33),
      pid: agentPID,
      children: [
        AXSnapshot(
          role: "AXApplication",
          pid: 200,
          children: [AXSnapshot(role: "AXMenuItem", identifier: "_aboutThisMacRequested:", pid: 200)]
        )
      ]
    )
    let tree = agentTree(windows: [(CGRect(x: 0, y: 0, width: 1512, height: 33), [silent])])
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup)
    #expect(bars[0].items.count == 1)
    #expect(bars[0].items[0].identifier == nil)
    #expect(bars[0].items[0].bundleID == "com.example.sync")
  }

  @Test func applesExtrasAreNamedFromTheMenuExtrasBarInOrder() {
    func hosting(x: CGFloat) -> AXSnapshot {
      let frame = CGRect(x: x, y: 0, width: 26, height: 33)
      return AXSnapshot(
        role: "AXGroup",
        frame: frame,
        pid: agentPID,
        children: [AXSnapshot(role: "AXGroup", subrole: "AXHostingView", frame: frame, pid: agentPID)]
      )
    }
    func extra(_ name: String, x: CGFloat) -> AXSnapshot {
      AXSnapshot(
        role: "AXGroup",
        pid: agentPID,
        children: [
          AXSnapshot(
            role: "AXMenuBarItem",
            identifier: "com.apple.menuextra.\(name)",
            frame: CGRect(x: x, y: -1440, width: 26, height: 22),
            pid: agentPID
          )
        ]
      )
    }
    var tree = agentTree(windows: [(CGRect(x: 0, y: 0, width: 1512, height: 33), [hosting(x: 1400), hosting(x: 1300)])])
    tree.children.append(
      AXSnapshot(
        role: "AXMenuBar",
        frame: CGRect(x: 1730, y: -1440, width: 272, height: 30),
        pid: agentPID,
        children: [extra("wifi", x: 1730), extra("clock", x: 1884)]
      )
    )
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup)
    #expect(bars.count == 1)
    #expect(bars[0].items.map(\.identifier) == ["com.apple.menuextra.wifi", "com.apple.menuextra.clock"])
    #expect(bars[0].items.map(\.bundleID) == [MenuBarTreeParser.agentBundleID, MenuBarTreeParser.agentBundleID])
  }

  @Test func itemsUnderTheOverflowIndicatorAreOffScreenAndComeFirst() {
    let indicator = AXSnapshot(
      role: "AXButton",
      identifier: "menu-bar-overflow-indicator",
      frame: CGRect(x: 879, y: 1, width: 18, height: 30),
      pid: agentPID
    )
    let tree = agentTree(windows: [
      (
        CGRect(x: 0, y: 0, width: 1512, height: 33),
        [slot(x: 904, owner: 200, identifier: "placed"), slot(x: 866, owner: 200, identifier: "overflowed"), indicator]
      )
    ])
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup)
    #expect(bars[0].items.map(\.identifier) == ["overflowed", "placed"])
    #expect(bars[0].items.map(\.isOnScreen) == [false, true])
    #expect(bars[0].overflowIndicator != nil)
  }

  @Test func aDisplayThatShowsOnlyAppsBorrowsItemNamesFromTheOneThatShowsButtons() {
    func appSlot(x: CGFloat, owner: Int32) -> AXSnapshot {
      AXSnapshot(
        role: "AXGroup",
        frame: CGRect(x: x, y: 0, width: 30, height: 30),
        pid: agentPID,
        children: [AXSnapshot(role: "AXApplication", pid: owner)]
      )
    }
    let tree = agentTree(windows: [
      (
        CGRect(x: 0, y: 0, width: 1512, height: 33),
        [
          slot(x: 1000, owner: 300, identifier: BaretoItems.alwaysHiddenDivider.key),
          slot(x: 1100, owner: 300, identifier: BaretoItems.hiddenDivider.key),
          slot(x: 1200, owner: 200, identifier: "sync"),
          slot(x: 1300, owner: 300, identifier: BaretoItems.appIcon.key),
        ]
      ),
      (
        CGRect(x: 1512, y: 0, width: 2560, height: 30),
        [
          appSlot(x: 3000, owner: 300), appSlot(x: 3100, owner: 300), appSlot(x: 3200, owner: 200),
          appSlot(x: 3300, owner: 300),
        ]
      ),
    ])
    let bars = MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup)
    #expect(
      bars[1].items.map(\.identifier) == [
        BaretoItems.alwaysHiddenDivider.key, BaretoItems.hiddenDivider.key, "sync", BaretoItems.appIcon.key,
      ]
    )
    #expect(bars[1].items.map(\.frame.minX) == [3000, 3100, 3200, 3300])
  }

  @Test func theWindowOfAnItemBeingDraggedIsNotABar() {
    let tree = agentTree(windows: [
      (CGRect(x: 0, y: 0, width: 1512, height: 33), [slot(x: 1400, owner: 200)]),
      (CGRect(x: 1200, y: 0, width: 72, height: 33), [slot(x: 1210, owner: 200)]),
    ])
    #expect(MenuBarTreeParser.parseAgent(tree: tree, agentPID: agentPID, appInfo: lookup).count == 1)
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

  @Test func theBarWithMostItemsInPlaceBeatsAnOverflowedMainDisplay() {
    let indicator = AXSnapshot(
      role: "AXButton",
      identifier: "menu-bar-overflow-indicator",
      frame: CGRect(x: 879, y: 1, width: 18, height: 30),
      pid: agentPID
    )
    let accessibility = FakeAccessibility()
    accessibility.trees[agentPID] = [
      .application: agentTree(windows: [
        (
          CGRect(x: 0, y: 0, width: 1512, height: 33),
          [slot(x: 866, owner: 200, identifier: "a"), slot(x: 1400, owner: 200, identifier: "b"), indicator]
        ),
        (
          CGRect(x: 1512, y: 0, width: 2560, height: 30),
          [slot(x: 3000, owner: 200, identifier: "a"), slot(x: 3100, owner: 200, identifier: "b")]
        ),
      ])
    ]
    let store = MenuBarItemStore(
      accessibility: accessibility,
      apps: FakeRunningApps(knownApps),
      strategy: .overflow,
      mainDisplayFrame: { CGRect(x: 0, y: 0, width: 1512, height: 982) }
    )
    store.refresh()
    #expect(store.items.map(\.frame.minX) == [3000, 3100])
  }

  @Test func hiddenItemsThatLeaveTheTreeAreRememberedWhileTheirAppRuns() {
    let bar = CGRect(x: 0, y: 0, width: 1512, height: 33)
    let revealed = agentTree(windows: [
      (
        bar,
        [
          slot(x: 1000, owner: 200, identifier: "tucked"),
          slot(x: 1100, owner: 300, identifier: BaretoItems.hiddenDivider.key),
          slot(x: 1300, owner: 300, identifier: BaretoItems.appIcon.key),
        ]
      )
    ])
    let collapsed = agentTree(windows: [
      (
        bar,
        [
          slot(x: 500, owner: 300, identifier: BaretoItems.hiddenDivider.key),
          slot(x: 1300, owner: 300, identifier: BaretoItems.appIcon.key),
        ]
      )
    ])
    let accessibility = FakeAccessibility()
    let apps = FakeRunningApps(knownApps)
    let store = MenuBarItemStore(
      accessibility: accessibility,
      apps: apps,
      strategy: .overflow,
      mainDisplayFrame: { CGRect(x: 0, y: 0, width: 1512, height: 982) }
    )
    accessibility.trees[agentPID] = [.application: revealed]
    store.refresh()
    #expect(store.sections.hidden.map(\.id.key) == ["tucked"])

    accessibility.trees[agentPID] = [.application: collapsed]
    store.revealStateChanged(to: .collapsed)
    store.refresh()
    #expect(store.sections.hidden.map(\.id.key) == ["tucked"])
    #expect(store.sections.hidden.first?.isOnScreen == false)
    #expect(store.items.first?.id.key == "tucked")
    #expect(store.hiddenSectionsSignature.map(\.key) == [BaretoItems.alwaysHiddenDivider.key, "tucked"])

    // Just after revealing, the bar may not list the item yet: it must not be forgotten.
    store.revealStateChanged(to: RevealState(hiddenShown: true))
    store.refresh()
    #expect(store.sections.hidden.map(\.id.key) == ["tucked"])

    // A read in which the divider cannot be recognized (it is mid-animation) changes nothing,
    // even though the item is in the bar and looks shown.
    accessibility.trees[agentPID] = [
      .application: agentTree(windows: [
        (bar, [slot(x: 1000, owner: 200, identifier: "tucked"), slot(x: 1300, owner: 300, identifier: "icon")])
      ])
    ]
    store.revealStateChanged(to: .collapsed)
    store.refresh()
    #expect(store.sections.hidden.map(\.id.key) == ["tucked"])
    #expect(store.sections.shown.map(\.id.key) == ["icon"])

    // Once its app quits there is nothing left to show.
    store.revealStateChanged(to: .collapsed)
    apps.running.removeAll { $0.pid == 200 }
    store.refresh()
    #expect(store.sections.hidden.isEmpty)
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
