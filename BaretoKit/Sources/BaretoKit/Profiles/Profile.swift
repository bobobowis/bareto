import Foundation

/// A key combination, stored the way Carbon hot keys describe it.
public struct Hotkey: Codable, Equatable, Hashable, Sendable {
  public var keyCode: Int
  public var modifiers: Int

  public init(keyCode: Int, modifiers: Int) {
    self.keyCode = keyCode
    self.modifiers = modifiers
  }
}

/// Which items sit in which section, each list in bar order (leftmost first).
public struct BarLayout: Codable, Equatable, Sendable {
  public var shown: [MenuItemID]
  public var hidden: [MenuItemID]
  public var alwaysHidden: [MenuItemID]

  public init(shown: [MenuItemID] = [], hidden: [MenuItemID] = [], alwaysHidden: [MenuItemID] = []) {
    self.shown = shown
    self.hidden = hidden
    self.alwaysHidden = alwaysHidden
  }

  public init(_ sections: SectionResolver.Result) {
    self.init(
      shown: sections.shown.map(\.id),
      hidden: sections.hidden.map(\.id),
      alwaysHidden: sections.alwaysHidden.map(\.id)
    )
  }

  public var isEmpty: Bool { shown.isEmpty && hidden.isEmpty && alwaysHidden.isEmpty }

  public func items(in section: MenuBarSection) -> [MenuItemID] {
    switch section {
    case .shown: shown
    case .hidden: hidden
    case .alwaysHidden: alwaysHidden
    }
  }

  public func section(of id: MenuItemID) -> MenuBarSection? {
    MenuBarSection.allCases.first { items(in: $0).contains(id) }
  }

  public mutating func remove(_ id: MenuItemID) {
    shown.removeAll { $0 == id }
    hidden.removeAll { $0 == id }
    alwaysHidden.removeAll { $0 == id }
  }

  /// Puts `id` into `section` at `index` (clamped), removing it from wherever it was.
  public mutating func place(_ id: MenuItemID, in section: MenuBarSection, at index: Int? = nil) {
    remove(id)
    var list = items(in: section)
    list.insert(id, at: min(max(index ?? list.count, 0), list.count))
    switch section {
    case .shown: shown = list
    case .hidden: hidden = list
    case .alwaysHidden: alwaysHidden = list
    }
  }

  /// Rewrites saved IDs through `links` (see `ItemIdentity.relink`).
  public func relinked(_ links: [MenuItemID: MenuItemID]) -> BarLayout {
    BarLayout(
      shown: shown.map { links[$0] ?? $0 },
      hidden: hidden.map { links[$0] ?? $0 },
      alwaysHidden: alwaysHidden.map { links[$0] ?? $0 }
    )
  }
}

public struct Profile: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var layout: BarLayout
  public var hotkey: Hotkey?

  public init(id: UUID = UUID(), name: String, layout: BarLayout = BarLayout(), hotkey: Hotkey? = nil) {
    self.id = id
    self.name = name
    self.layout = layout
    self.hotkey = hotkey
  }
}

/// Settings that belong to an item whatever profile is active.
public struct ItemOptions: Codable, Equatable, Sendable {
  public var id: MenuItemID
  public var showOnUpdate: Bool
  public var showOnUpdateDuration: Double
  public var hotkey: Hotkey?

  public init(id: MenuItemID, showOnUpdate: Bool = false, showOnUpdateDuration: Double = 5, hotkey: Hotkey? = nil) {
    self.id = id
    self.showOnUpdate = showOnUpdate
    self.showOnUpdateDuration = showOnUpdateDuration
    self.hotkey = hotkey
  }

  public var isDefault: Bool { !showOnUpdate && hotkey == nil }
}
