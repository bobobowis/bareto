import Foundation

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

  /// Puts `id` into `section` at `index` (clamped), removing it from wherever it was. Without an
  /// index the item goes next to the boundary it crosses: the left end of the shown section, the
  /// right end of the others. The right end of the shown section belongs to Apple's own items,
  /// which cannot be moved and do not let others settle among them.
  public mutating func place(_ id: MenuItemID, in section: MenuBarSection, at index: Int? = nil) {
    remove(id)
    var list = items(in: section)
    let fallback = section == .shown ? 0 : list.count
    list.insert(id, at: min(max(index ?? fallback, 0), list.count))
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
  public var menuBarStyle: BarStyle
  public var secondaryBarStyle: BarStyle
  public var spacing: SpacingPreset

  public init(
    id: UUID = UUID(),
    name: String,
    layout: BarLayout = BarLayout(),
    menuBarStyle: BarStyle = BarStyle(),
    secondaryBarStyle: BarStyle = BarStyle(kind: .glass, cornerRadius: 12),
    spacing: SpacingPreset = .standard
  ) {
    self.id = id
    self.name = name
    self.layout = layout
    self.menuBarStyle = menuBarStyle
    self.secondaryBarStyle = secondaryBarStyle
    self.spacing = spacing
  }
}

/// Settings that belong to an item whatever profile is active.
public struct ItemOptions: Codable, Equatable, Sendable {
  public var id: MenuItemID
  public var showOnUpdate: Bool
  public var showOnUpdateDuration: Double

  public init(id: MenuItemID, showOnUpdate: Bool = false, showOnUpdateDuration: Double = 5) {
    self.id = id
    self.showOnUpdate = showOnUpdate
    self.showOnUpdateDuration = showOnUpdateDuration
  }

  public var isDefault: Bool { !showOnUpdate }
}
