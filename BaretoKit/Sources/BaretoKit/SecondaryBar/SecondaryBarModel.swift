import Combine
import Foundation

/// What the Secondary Bar shows and which entry the keyboard is on.
@MainActor
public final class SecondaryBarModel: ObservableObject {
  @Published public private(set) var items: [MenuBarItem] = []
  @Published public private(set) var selectedIndex = 0

  private let store: MenuBarItemStore
  private let activator: ItemActivator
  private let settings: () -> (bar: SecondaryBarSettings, notch: NotchSettings)
  private let screen: () -> BarScreen?
  public var onDismiss: (() -> Void)?
  /// When set, the bar lists exactly these items: this is how a group shows its members.
  public var restrictTo: [MenuItemID]?
  public var style: () -> BarStyle = { BarStyle(kind: .glass, cornerRadius: 12) }

  public init(
    store: MenuBarItemStore,
    activator: ItemActivator,
    settings: @escaping () -> (bar: SecondaryBarSettings, notch: NotchSettings),
    screen: @escaping () -> BarScreen?
  ) {
    self.store = store
    self.activator = activator
    self.settings = settings
    self.screen = screen
  }

  public var selectedItem: MenuBarItem? { items.indices.contains(selectedIndex) ? items[selectedIndex] : nil }

  /// Rebuilds the list in bar order: always hidden, hidden, then shown items the notch covers.
  public func reload() {
    if let restrictTo {
      items = restrictTo.compactMap { id in store.items.first { $0.id == id } }
      selectedIndex = min(selectedIndex, max(items.count - 1, 0))
      return
    }
    let current = settings()
    var list: [MenuBarItem] = []
    if current.bar.includeAlwaysHidden { list += store.sections.alwaysHidden }
    list += store.sections.hidden
    if current.notch.showBlockedInSecondaryBar, let screen = screen() {
      list += NotchGeometry.blockedItems(store.sections.shown, on: screen)
    }
    items = list.filter { $0.baretoKind == nil || $0.baretoKind == .widget || $0.baretoKind == .group }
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

  @discardableResult
  public func activateSelected() async -> ActivationOutcome? {
    guard let item = selectedItem else { return nil }
    return await activate(item)
  }

  @discardableResult
  public func activate(_ item: MenuBarItem) async -> ActivationOutcome {
    select(item.id)
    onDismiss?()
    return await activator.activate(item.id)
  }
}
