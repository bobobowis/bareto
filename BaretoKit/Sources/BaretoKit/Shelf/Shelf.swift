import Foundation

/// A named set of items, shown as one block in the Shelf and the Secondary Bar.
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

/// The Shelf: Bareto's own dropdown of every menu bar item, in groups.
public struct ShelfSettings: Codable, Equatable, Sendable {
  /// Clicking the Bareto icon opens the Shelf.
  public var openOnIconClick: Bool
  public var groups: [ShelfGroup]
  public init(openOnIconClick: Bool = true, groups: [ShelfGroup] = []) {
    self.openOnIconClick = openOnIconClick
    self.groups = groups
  }
}

/// Which of the Shelf's blocks an item is filed under.
public enum ShelfPlacement: Hashable, Sendable {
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

  /// The Shelf's blocks: each group with the items it names, in the group's order, then the
  /// items no group names. Empty blocks are left out.
  public static func sections(items: [MenuBarItem], groups: [ShelfGroup]) -> [ShelfSection] {
    var remaining = items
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

  public static func placement(of id: MenuItemID, groups: [ShelfGroup]) -> ShelfPlacement {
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
