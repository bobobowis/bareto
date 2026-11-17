import CoreGraphics

/// Works out which section each item is in from where it sits relative to the two dividers.
///
/// Left to right the bar reads: always hidden · [always-hidden divider] · hidden ·
/// [hidden divider] · shown. Dividers and fillers belong to no section.
public enum SectionResolver {
  public struct Result: Equatable, Sendable {
    public var shown: [MenuBarItem] = []
    public var hidden: [MenuBarItem] = []
    public var alwaysHidden: [MenuBarItem] = []

    public func items(in section: MenuBarSection) -> [MenuBarItem] {
      switch section {
      case .shown: shown
      case .hidden: hidden
      case .alwaysHidden: alwaysHidden
      }
    }

    public func section(of id: MenuItemID) -> MenuBarSection? {
      MenuBarSection.allCases.first { items(in: $0).contains { $0.id == id } }
    }
  }

  /// `items` must be in bar order, leftmost first. Order is used rather than frames because
  /// overflowed items report no usable frame.
  public static func resolve(_ items: [MenuBarItem]) -> Result {
    let hiddenIndex = items.firstIndex { $0.baretoKind == .hiddenDivider }
    let alwaysHiddenIndex = items.firstIndex { $0.baretoKind == .alwaysHiddenDivider }
    var result = Result()
    for (index, item) in items.enumerated() {
      if item.isDivider || item.baretoKind == .filler { continue }
      guard let hiddenIndex else {
        result.shown.append(item)
        continue
      }
      if index > hiddenIndex {
        result.shown.append(item)
      } else if let alwaysHiddenIndex, alwaysHiddenIndex < hiddenIndex, index < alwaysHiddenIndex {
        result.alwaysHidden.append(item)
      } else {
        result.hidden.append(item)
      }
    }
    return result
  }

  public static func sortedByPosition(_ items: [MenuBarItem]) -> [MenuBarItem] {
    items.sorted { $0.frame.minX < $1.frame.minX }
  }
}
