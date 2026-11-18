import AppKit
import Combine

/// What the Shelf shows.
@MainActor
public final class ShelfModel: ObservableObject {
  @Published public private(set) var sections: [ShelfSection] = []

  private let store: MenuBarItemStore
  private let settings: () -> ShelfSettings
  public var onOpen: ((MenuBarItem) -> Void)?
  public var onEdit: (() -> Void)?

  public init(store: MenuBarItemStore, settings: @escaping () -> ShelfSettings) {
    self.store = store
    self.settings = settings
  }

  /// Other apps' items: all of them, or, when Bareto also hides items, the ones out of the bar.
  /// Apple's own (Wi-Fi, Control Center, the clock) are always in the bar and are left out, as
  /// are Bareto's own.
  public func reload() {
    let current = settings()
    let pool =
      current.hidesItems
      ? store.sections.alwaysHidden + store.sections.hidden
      : store.sections.alwaysHidden + store.sections.hidden + store.sections.shown
    let items = pool.filter { $0.baretoKind == nil && $0.id.bundleID != MenuBarTreeParser.agentBundleID }
    sections = ShelfLayout.sections(hidden: items, groups: current.groups)
  }
}

/// Opens an item from the Shelf without bringing it back into the menu bar.
///
/// On macOS 27 an item's menu hangs off the item in its app's own extras bar and can be read
/// there while the item is out of the menu bar. So the menu is rebuilt as a menu of Bareto's
/// own, shown under the pointer, and the chosen entry is pressed in the owning app. An item
/// without a readable menu (one that opens a window or a popover) is opened the old way: its
/// section is revealed in the bar and the item pressed.
@MainActor
public final class ShelfItemOpener: NSObject {
  private let store: MenuBarItemStore
  private let accessibility: any AccessibilityReading
  private let fallback: (MenuItemID) async -> Void
  private var pending: (target: (pid: Int32, root: AXRoot, path: [Int]), item: MenuItemID, entries: [MenuEntry])?

  public init(
    store: MenuBarItemStore,
    accessibility: any AccessibilityReading,
    fallback: @escaping (MenuItemID) async -> Void
  ) {
    self.store = store
    self.accessibility = accessibility
    self.fallback = fallback
  }

  /// The entries of `item`'s menu, read from the owning app. Empty when it has no readable menu.
  public func entries(of item: MenuBarItem) -> (target: (pid: Int32, root: AXRoot, path: [Int]), entries: [MenuEntry]) {
    let target = store.menuTarget(for: item)
    guard let tree = accessibility.snapshot(pid: target.pid, root: target.root, maxDepth: target.path.count + 6)
    else { return (target, []) }
    var node = tree
    for index in target.path {
      guard node.children.indices.contains(index) else { return (target, []) }
      node = node.children[index]
    }
    return (target, MenuContentsReader.entries(in: node))
  }

  public func open(_ item: MenuBarItem) {
    let found = entries(of: item)
    guard !found.entries.isEmpty else {
      // No menu to rebuild: the item opens a window or a popover of its own. It is pressed in
      // its app directly; only if the app refuses is it pressed through the menu bar.
      let pressed = accessibility.perform(
        "AXPress", pid: found.target.pid, root: found.target.root, path: found.target.path)
      if !pressed { Task { await fallback(item.id) } }
      return
    }
    pending = (found.target, item.id, found.entries)
    let menu = NSMenu(title: item.title)
    let header = NSMenuItem(title: item.title, action: nil, keyEquivalent: "")
    header.isEnabled = false
    menu.addItem(header)
    menu.addItem(.separator())
    for (index, entry) in found.entries.enumerated() {
      let row = NSMenuItem(title: entry.title, action: #selector(pick(_:)), keyEquivalent: "")
      row.target = self
      row.tag = index
      menu.addItem(row)
    }
    menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
  }

  /// Presses entry `index` of the menu last read. Returns false when the owning app refused.
  @discardableResult
  public func press(entry index: Int) -> Bool {
    guard let pending, pending.entries.indices.contains(index) else { return false }
    let path = pending.target.path + pending.entries[index].path
    return accessibility.perform("AXPress", pid: pending.target.pid, root: pending.target.root, path: path)
  }

  @objc private func pick(_ sender: NSMenuItem) {
    guard let pending else { return }
    if !press(entry: sender.tag) {
      // The app would not take the press on a closed menu: open the item itself instead.
      Task { await fallback(pending.item) }
    }
  }
}
