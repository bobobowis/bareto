import CoreGraphics
import Foundation

/// Stable identity of a menu bar item across launches: the owning app plus a key within that app.
public struct MenuItemID: Hashable, Codable, Sendable, CustomStringConvertible {
  public let bundleID: String
  public let key: String

  public init(bundleID: String, key: String) {
    self.bundleID = bundleID
    self.key = key
  }

  public var description: String { "\(bundleID)/\(key)" }
}

/// The items Bareto itself puts in the menu bar.
public enum BaretoItemKind: String, Codable, Sendable {
  case appIcon
  case hiddenDivider
  case alwaysHiddenDivider
  case filler
  case spacer
  case group
  case widget
}

public struct MenuBarItem: Equatable, Sendable, Identifiable {
  public let id: MenuItemID
  /// Human-readable name: the item's own label when it has one, otherwise the app name.
  public var title: String
  public var ownerName: String
  public var pid: Int32
  /// Global display coordinates, origin at the top-left of the main display.
  public var frame: CGRect
  /// `nil` for other apps' items.
  public var baretoKind: BaretoItemKind?
  /// Index path of the element inside the accessibility tree it was read from.
  public var path: [Int]
  /// False when the system has overflowed the item out of the bar.
  public var isOnScreen: Bool

  public init(
    id: MenuItemID,
    title: String,
    ownerName: String,
    pid: Int32,
    frame: CGRect,
    baretoKind: BaretoItemKind? = nil,
    path: [Int] = [],
    isOnScreen: Bool = true
  ) {
    self.id = id
    self.title = title
    self.ownerName = ownerName
    self.pid = pid
    self.frame = frame
    self.baretoKind = baretoKind
    self.path = path
    self.isOnScreen = isOnScreen
  }

  public var isDivider: Bool { baretoKind == .hiddenDivider || baretoKind == .alwaysHiddenDivider }
}

public enum BaretoItems {
  public static let bundleID = "dev.bareto.Bareto"
  public static let appIcon = MenuItemID(bundleID: bundleID, key: "icon")
  public static let hiddenDivider = MenuItemID(bundleID: bundleID, key: "divider.hidden")
  public static let alwaysHiddenDivider = MenuItemID(bundleID: bundleID, key: "divider.alwaysHidden")

  public static func isFiller(_ id: MenuItemID, group: String) -> Bool {
    id.bundleID == bundleID && id.key.hasPrefix("filler.\(group).")
  }

  public static func kind(forKey key: String) -> BaretoItemKind? {
    switch key {
    case appIcon.key: .appIcon
    case hiddenDivider.key: .hiddenDivider
    case alwaysHiddenDivider.key: .alwaysHiddenDivider
    default:
      if key.hasPrefix("filler.") {
        .filler
      } else if key.hasPrefix("spacer.") {
        .spacer
      } else if key.hasPrefix("group.") {
        .group
      } else if key.hasPrefix("widget.") {
        .widget
      } else {
        nil
      }
    }
  }
}
