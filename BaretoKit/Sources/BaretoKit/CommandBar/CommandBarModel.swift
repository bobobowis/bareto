import Combine
import Foundation

public enum CommandBarSection: String, CaseIterable, Sendable {
  case items = "Menu Bar Items"
  case menu = "Menu"
  case profiles = "Profiles"
  case actions = "Actions"
  case clipboard = "Clipboard"
}

public struct CommandBarResult: Identifiable, Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    case item(MenuItemID)
    case menuEntry(path: [Int])
    case profile(UUID)
    case action(CommandBarAction)
    case clipboard(UUID)
  }

  public var kind: Kind
  public var title: String
  public var subtitle: String?
  public var section: CommandBarSection

  public var id: String {
    switch kind {
    case .item(let id): "item:\(id)"
    case .menuEntry(let path): "menu:\(path.map(String.init).joined(separator: "."))"
    case .profile(let id): "profile:\(id)"
    case .action(let action): "action:\(action.rawValue)"
    case .clipboard(let id): "clip:\(id)"
    }
  }
}

public enum CommandBarAction: String, CaseIterable, Sendable {
  case toggleHidden
  case toggleAlwaysHidden
  case toggleSecondaryBar
  case openSettings

  var title: String {
    switch self {
    case .toggleHidden: "Show or Hide Hidden Items"
    case .toggleAlwaysHidden: "Show or Hide Always-Hidden Items"
    case .toggleSecondaryBar: "Show or Hide the Secondary Bar"
    case .openSettings: "Open Bareto Settings"
    }
  }
}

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

/// The Command Bar: one search field over menu bar items, their menus, profiles, actions and
/// clipboard history. Everything is reachable from the keyboard.
@MainActor
public final class CommandBarModel: ObservableObject {
  public struct Handlers {
    public var activateItem: (MenuItemID) async -> Void
    public var switchProfile: (UUID) -> Void
    public var perform: (CommandBarAction) -> Void
    public var paste: () -> Void
    public var dismiss: () -> Void

    public init(
      activateItem: @escaping (MenuItemID) async -> Void,
      switchProfile: @escaping (UUID) -> Void,
      perform: @escaping (CommandBarAction) -> Void,
      paste: @escaping () -> Void,
      dismiss: @escaping () -> Void
    ) {
      self.activateItem = activateItem
      self.switchProfile = switchProfile
      self.perform = perform
      self.paste = paste
      self.dismiss = dismiss
    }
  }

  @Published public var query = "" { didSet { if query != oldValue { rebuild() } } }
  @Published public private(set) var results: [CommandBarResult] = []
  @Published public private(set) var selectedIndex = 0
  /// Set while the bar is showing the entries of one item's menu.
  @Published public private(set) var drilledItem: MenuBarItem?

  private let store: MenuBarItemStore
  private let accessibility: any AccessibilityReading
  private let clipboard: ClipboardHistory
  private let profiles: () -> [Profile]
  private let clipboardEnabled: () -> Bool
  public var handlers: Handlers
  private var menuEntries: [MenuEntry] = []
  private let menuSettle: Duration
  static let clipboardPreviewLength = 80

  public init(
    store: MenuBarItemStore,
    accessibility: any AccessibilityReading,
    clipboard: ClipboardHistory,
    profiles: @escaping () -> [Profile],
    clipboardEnabled: @escaping () -> Bool,
    handlers: Handlers,
    menuSettle: Duration = .milliseconds(350)
  ) {
    self.store = store
    self.accessibility = accessibility
    self.clipboard = clipboard
    self.profiles = profiles
    self.clipboardEnabled = clipboardEnabled
    self.handlers = handlers
    self.menuSettle = menuSettle
  }

  public var selected: CommandBarResult? { results.indices.contains(selectedIndex) ? results[selectedIndex] : nil }

  /// Called each time the bar opens.
  public func reset() {
    drilledItem = nil
    menuEntries = []
    query = ""
    rebuild()
  }

  public func moveSelection(by delta: Int) {
    guard !results.isEmpty else { return }
    selectedIndex = ((selectedIndex + delta) % results.count + results.count) % results.count
  }

  /// ⌘1…⌘9 run the result at that position directly.
  public func runQuickPick(_ number: Int) async { await run(at: number - 1) }

  public func run(at index: Int) async {
    guard results.indices.contains(index) else { return }
    selectedIndex = index
    await runSelected()
  }

  public func runSelected() async {
    guard let result = selected else { return }
    switch result.kind {
    case .item(let id):
      handlers.dismiss()
      await handlers.activateItem(id)
    case .menuEntry(let path):
      guard let target = drilledTarget else { return }
      accessibility.perform("AXPress", pid: target.pid, root: target.root, path: target.path + path)
      handlers.dismiss()
    case .profile(let id):
      handlers.dismiss()
      handlers.switchProfile(id)
    case .action(let action):
      handlers.dismiss()
      handlers.perform(action)
    case .clipboard(let id):
      guard let entry = clipboard.entries.first(where: { $0.id == id }) else { return }
      clipboard.copyToPasteboard(entry)
      handlers.dismiss()
      handlers.paste()
    }
  }

  /// Lists the entries of the selected item's menu, so they can be searched and run. The menu is
  /// read as it stands; only an app that builds its menu on demand has it opened first.
  public func drillIntoSelected() async {
    guard case .item(let id) = selected?.kind, let item = store.items.first(where: { $0.id == id }) else { return }
    var target = store.menuTarget(for: item)
    var entries = readEntries(at: target)
    if entries.isEmpty {
      await handlers.activateItem(id)
      try? await Task.sleep(for: menuSettle)
      store.refresh()
      guard let current = store.items.first(where: { $0.id == id }) else { return }
      target = store.menuTarget(for: current)
      entries = readEntries(at: target)
    }
    guard !entries.isEmpty else { return }
    menuEntries = entries
    drilledItem = item
    drilledTarget = target
    query = ""
    rebuild()
  }

  private var drilledTarget: (pid: Int32, root: AXRoot, path: [Int])?

  private func readEntries(at target: (pid: Int32, root: AXRoot, path: [Int])) -> [MenuEntry] {
    guard let tree = accessibility.snapshot(pid: target.pid, root: target.root, maxDepth: target.path.count + 6),
      let element = Self.node(in: tree, at: target.path)
    else { return [] }
    return MenuContentsReader.entries(in: element)
  }

  /// Leaves a drilled-in menu. Returns false when there was nothing to leave.
  public func leaveMenu() -> Bool {
    guard drilledItem != nil else { return false }
    drilledItem = nil
    menuEntries = []
    query = ""
    rebuild()
    return true
  }

  static func node(in tree: AXSnapshot, at path: [Int]) -> AXSnapshot? {
    var node = tree
    for index in path {
      guard node.children.indices.contains(index) else { return nil }
      node = node.children[index]
    }
    return node
  }

  func rebuild() {
    var built: [CommandBarResult] = []
    if drilledItem != nil {
      built = FuzzyMatcher.rank(menuEntries, query: query) { [$0.title] }.map {
        CommandBarResult(kind: .menuEntry(path: $0.path), title: $0.title, subtitle: nil, section: .menu)
      }
    } else {
      let items = store.items.filter { $0.baretoKind == nil || $0.baretoKind == .widget }
      built += FuzzyMatcher.rank(items, query: query) { [$0.title, $0.ownerName] }.map {
        CommandBarResult(
          kind: .item($0.id),
          title: $0.title,
          subtitle: $0.title == $0.ownerName ? nil : $0.ownerName,
          section: .items
        )
      }
      built += FuzzyMatcher.rank(profiles(), query: query) { [$0.name, "profile \($0.name)"] }.map {
        CommandBarResult(kind: .profile($0.id), title: $0.name, subtitle: "Switch profile", section: .profiles)
      }
      built += FuzzyMatcher.rank(CommandBarAction.allCases, query: query) { [$0.title] }.map {
        CommandBarResult(kind: .action($0), title: $0.title, subtitle: nil, section: .actions)
      }
      if clipboardEnabled() {
        built += FuzzyMatcher.rank(clipboard.entries, query: query) { [$0.text] }.map {
          CommandBarResult(
            kind: .clipboard($0.id),
            title: Self.preview($0.text),
            subtitle: "Paste",
            section: .clipboard
          )
        }
      }
    }
    results = built
    selectedIndex = 0
  }

  static func preview(_ text: String) -> String {
    let flattened = text.split(whereSeparator: \.isNewline).joined(separator: " ")
    let trimmed = flattened.trimmingCharacters(in: .whitespaces)
    return trimmed.count > clipboardPreviewLength ? String(trimmed.prefix(clipboardPreviewLength)) + "…" : trimmed
  }
}
