import Foundation

/// A named set of hidden items, shown as one block in the Shelf.
public struct ShelfGroup: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var members: [MenuItemID]

  public init(id: UUID = UUID(), name: String, members: [MenuItemID] = []) {
    self.id = id
    self.name = name
    self.members = members
  }
}

/// The Shelf: Bareto's own dropdown of the items kept out of the menu bar.
public struct ShelfSettings: Codable, Equatable, Sendable {
  /// Clicking the Bareto icon opens the Shelf instead of bringing the items back into the bar.
  public var openOnIconClick: Bool
  public var groups: [ShelfGroup]
  /// Off by default: Bareto leaves the menu bar exactly as it is and the Shelf lists every item.
  /// On, Bareto also takes the grouped items out of the bar, which it can only do by dragging
  /// them (macOS offers no other way), and the Shelf lists what is out of the bar.
  public var hidesItems: Bool

  public init(openOnIconClick: Bool = true, groups: [ShelfGroup] = [], hidesItems: Bool = false) {
    self.openOnIconClick = openOnIconClick
    self.groups = groups
    self.hidesItems = hidesItems
  }
}

/// Where the owner wants an item: in the menu bar, or out of it in one of the Shelf's blocks.
public enum ShelfPlacement: Hashable, Sendable {
  case menuBar
  case ungrouped
  case group(UUID)
}

/// One block of the Shelf as displayed.
public struct ShelfSection: Equatable, Identifiable, Sendable {
  public var id: String
  public var title: String
  public var items: [MenuBarItem]
}

public enum ShelfLayout {
  public static let ungroupedTitle = "Other"

  /// The Shelf's blocks: each group with the hidden items it names, in the group's order, then
  /// the hidden items no group names. Empty blocks are left out. A group only ever shows items
  /// that really are out of the bar.
  public static func sections(hidden: [MenuBarItem], groups: [ShelfGroup]) -> [ShelfSection] {
    var remaining = hidden
    var sections: [ShelfSection] = []
    for group in groups {
      let members = group.members.compactMap { id in remaining.first { $0.id == id } }
      remaining.removeAll { item in members.contains { $0.id == item.id } }
      if !members.isEmpty {
        sections.append(ShelfSection(id: group.id.uuidString, title: group.name, items: members))
      }
    }
    if !remaining.isEmpty {
      // The title is only needed to tell this block from named ones.
      let title = sections.isEmpty ? "" : ungroupedTitle
      sections.append(ShelfSection(id: "ungrouped", title: title, items: remaining))
    }
    return sections
  }

  public static func placement(of id: MenuItemID, isHidden: Bool, groups: [ShelfGroup]) -> ShelfPlacement {
    guard isHidden else { return .menuBar }
    if let group = groups.first(where: { $0.members.contains(id) }) { return .group(group.id) }
    return .ungrouped
  }

  /// `groups` with `id` filed under `placement`. An item is in one group at most.
  public static func groups(_ groups: [ShelfGroup], placing id: MenuItemID, at placement: ShelfPlacement)
    -> [ShelfGroup]
  {
    groups.map { group in
      var group = group
      group.members.removeAll { $0 == id }
      if case .group(let target) = placement, target == group.id { group.members.append(id) }
      return group
    }
  }

  /// Rows of at most `columns` items, for the icon grid.
  public static func rows<Element>(_ items: [Element], columns: Int) -> [[Element]] {
    guard columns > 0 else { return [items] }
    return stride(from: 0, to: items.count, by: columns).map { Array(items[$0..<min($0 + columns, items.count)]) }
  }
}
