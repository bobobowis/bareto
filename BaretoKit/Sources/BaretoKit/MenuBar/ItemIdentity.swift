import CoreGraphics
import Foundation

/// A menu bar item as read from the system, before it has a stable identity.
public struct RawMenuItem: Equatable, Sendable {
  public var bundleID: String
  public var ownerName: String
  public var pid: Int32
  public var identifier: String?
  public var title: String?
  public var label: String?
  public var frame: CGRect
  public var path: [Int]
  public var isOnScreen: Bool

  public init(
    bundleID: String,
    ownerName: String,
    pid: Int32,
    identifier: String? = nil,
    title: String? = nil,
    label: String? = nil,
    frame: CGRect = .zero,
    path: [Int] = [],
    isOnScreen: Bool = true
  ) {
    self.bundleID = bundleID
    self.ownerName = ownerName
    self.pid = pid
    self.identifier = identifier
    self.title = title
    self.label = label
    self.frame = frame
    self.path = path
    self.isOnScreen = isOnScreen
  }
}

public enum ItemIdentity {
  /// The part of an ID that tells one app's items apart. Preference order: the accessibility
  /// identifier (stable by design), then the label, then the title. Digits are dropped from
  /// labels and titles because many items show live values there ("82%", "10:41").
  public static func baseKey(identifier: String?, label: String?, title: String?) -> String {
    if let identifier = identifier?.trimmingCharacters(in: .whitespaces), !identifier.isEmpty {
      return identifier
    }
    for text in [label, title] {
      if let normalized = normalize(text) { return normalized }
    }
    return "item"
  }

  static func normalize(_ text: String?) -> String? {
    guard let text else { return nil }
    let kept = text.lowercased().unicodeScalars.map { scalar -> Character in
      CharacterSet.letters.contains(scalar) ? Character(scalar) : " "
    }
    let words = String(kept).split(separator: " ")
    return words.isEmpty ? nil : words.joined(separator: "-")
  }

  /// Turns raw items (in bar order) into identified items. When one app has several items with
  /// the same key they are numbered left to right: `key`, `key#2`, `key#3`.
  public static func identify(_ raws: [RawMenuItem]) -> [MenuBarItem] {
    var seen: [MenuItemID: Int] = [:]
    let itemsPerApp = Dictionary(grouping: raws, by: \.bundleID).mapValues(\.count)
    return raws.map { raw in
      let base = baseKey(identifier: raw.identifier, label: raw.label, title: raw.title)
      let baseID = MenuItemID(bundleID: raw.bundleID, key: base)
      let count = (seen[baseID] ?? 0) + 1
      seen[baseID] = count
      let id = count == 1 ? baseID : MenuItemID(bundleID: raw.bundleID, key: "\(base)#\(count)")
      let isOwn = raw.bundleID == BaretoItems.bundleID
      return MenuBarItem(
        id: id,
        title: displayTitle(for: raw, isOnlyItemOfApp: itemsPerApp[raw.bundleID] == 1),
        ownerName: raw.ownerName,
        pid: raw.pid,
        frame: raw.frame,
        // One of Bareto's own items that could not be named (its button is briefly unreadable
        // while it is being shown or hidden) is never a user's item: it counts as structure.
        baretoKind: isOwn ? BaretoItems.kind(forKey: base) ?? .filler : nil,
        path: raw.path,
        isOnScreen: raw.isOnScreen
      )
    }
  }

  /// The app's name when the app has a single item: many items carry labels meant for code
  /// ("menubarIcon") or none at all. An app with several items needs the labels to tell them
  /// apart. Live values after a comma ("Wi‑Fi, connected, 3 bars") are dropped.
  static func displayTitle(for raw: RawMenuItem, isOnlyItemOfApp: Bool = false) -> String {
    if isOnlyItemOfApp, raw.bundleID != MenuBarTreeParser.agentBundleID { return raw.ownerName }
    for text in [raw.label, raw.title] {
      let name = text?.split(separator: ",").first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines)
      if let name, !name.isEmpty { return name }
    }
    return raw.ownerName
  }

  /// Matches saved IDs that no longer exist to live ones. An app that renames its only
  /// unmatched item keeps its saved settings; anything ambiguous is left unmatched.
  public static func relink(saved: [MenuItemID], live: [MenuItemID]) -> [MenuItemID: MenuItemID] {
    let liveSet = Set(live)
    let savedSet = Set(saved)
    let orphans = Dictionary(grouping: saved.filter { !liveSet.contains($0) }, by: \.bundleID)
    let strangers = Dictionary(grouping: live.filter { !savedSet.contains($0) }, by: \.bundleID)
    var links: [MenuItemID: MenuItemID] = [:]
    for (bundleID, orphaned) in orphans {
      guard orphaned.count == 1, let candidates = strangers[bundleID], candidates.count == 1 else { continue }
      links[orphaned[0]] = candidates[0]
    }
    return links
  }
}
