import Foundation
import Testing

@testable import BaretoKit

@Suite struct MenuContentsReaderTests {
  @Test func menuEntriesAreFlattenedWithTheirPaths() {
    let menu = AXSnapshot(
      role: "AXMenu",
      children: [
        AXSnapshot(role: "AXMenuItem", title: "Pause Syncing"),
        AXSnapshot(role: "AXMenuItem", title: ""),
        AXSnapshot(
          role: "AXMenuItem",
          title: "Export",
          children: [AXSnapshot(role: "AXMenu", children: [AXSnapshot(role: "AXMenuItem", title: "PDF")])]
        ),
        AXSnapshot(role: "AXMenuItem", title: "Quit"),
      ]
    )
    let item = AXSnapshot(role: "AXMenuBarItem", children: [menu])
    let entries = MenuContentsReader.entries(in: item)
    #expect(entries.map(\.title) == ["Pause Syncing", "Export ▸ PDF", "Quit"])
    #expect(entries.map(\.path) == [[0, 0], [0, 2, 0, 0], [0, 3]])
  }

  @Test func anItemWithoutAnOpenMenuHasNoEntries() {
    #expect(MenuContentsReader.entries(in: AXSnapshot(role: "AXMenuBarItem")).isEmpty)
  }
}
