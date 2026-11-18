import Combine
import Foundation

/// What the Secondary Bar shows and which entry the keyboard is on.
@MainActor
public final class SecondaryBarModel: ObservableObject {
  @Published public private(set) var items: [MenuBarItem] = []
  @Published public private(set) var selectedIndex = 0

  private let store: MenuBarItemStore
  private let groups: () -> [ShelfGroup]
  private let open: (MenuBarItem) -> Void
  public var onDismiss: (() -> Void)?
  /// When set, the bar lists exactly these items: this is how a group shows its members.
  public var restrictTo: [MenuItemID]?
  public var style: () -> BarStyle = { BarStyle(kind: .glass, cornerRadius: 12) }

  public init(
    store: MenuBarItemStore,
    groups: @escaping () -> [ShelfGroup],
    open: @escaping (MenuBarItem) -> Void
  ) {
    self.store = store
    self.groups = groups
    self.open = open
  }

  public var selectedItem: MenuBarItem? { items.indices.contains(selectedIndex) ? items[selectedIndex] : nil }

  /// Rebuilds the list: the same items as the Shelf, group after group, then the ungrouped.
  public func reload() {
    if let restrictTo {
      items = restrictTo.compactMap { id in store.items.first { $0.id == id } }
    } else {
      items = ShelfLayout.sections(items: ShelfModel.items(in: store), groups: groups()).flatMap(\.items)
    }
    selectedIndex = min(selectedIndex, max(items.count - 1, 0))
  }

  /// Moves the selection, wrapping at both ends.
  public func moveSelection(by delta: Int) {
    guard !items.isEmpty else { return }
    selectedIndex = ((selectedIndex + delta) % items.count + items.count) % items.count
  }

  public func select(_ id: MenuItemID) {
    if let index = items.firstIndex(where: { $0.id == id }) { selectedIndex = index }
  }

  public func activateSelected() {
    if let item = selectedItem { activate(item) }
  }

  public func activate(_ item: MenuBarItem) {
    select(item.id)
    onDismiss?()
    open(item)
  }
}
