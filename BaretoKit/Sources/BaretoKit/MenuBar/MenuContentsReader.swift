import Foundation

/// A menu entry read from an item's open menu.
public struct MenuEntry: Equatable, Sendable {
  public var title: String
  /// Index path from the item's element to the entry.
  public var path: [Int]
}

public enum MenuContentsReader {
  /// Flattens the `AXMenu` under an item into its selectable entries. Submenu entries carry
  /// their parents' titles ("Export ▸ PDF").
  public static func entries(in item: AXSnapshot) -> [MenuEntry] {
    var result: [MenuEntry] = []
    func walk(_ node: AXSnapshot, path: [Int], prefix: String) {
      for (index, child) in node.children.enumerated() {
        let childPath = path + [index]
        if child.role == "AXMenuItem", let title = child.title, !title.isEmpty {
          let full = prefix.isEmpty ? title : "\(prefix) ▸ \(title)"
          let hasSubmenu = child.children.contains { $0.role == "AXMenu" }
          if !hasSubmenu { result.append(MenuEntry(title: full, path: childPath)) }
          walk(child, path: childPath, prefix: full)
        } else {
          walk(child, path: childPath, prefix: prefix)
        }
      }
    }
    walk(item, path: [], prefix: "")
    return result
  }
}
