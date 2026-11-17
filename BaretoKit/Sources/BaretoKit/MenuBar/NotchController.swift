import Combine
import Foundation

/// Deals with shown items the user cannot see: under the notch, or dropped from a crowded bar.
@MainActor
public final class NotchController: ObservableObject {
  @Published public private(set) var blocked: [MenuBarItem] = []
  @Published public private(set) var hasNotch = false
  @Published public private(set) var isWorking = false
  @Published public private(set) var message: String?

  private let model: AppModel
  private let store: MenuBarItemStore
  private let coordinator: LayoutCoordinator
  private let screens: () -> [BarScreen]
  /// The layout in force before a swap, so a second swap can put it back exactly.
  private var layoutBeforeSwap: BarLayout?

  public init(
    model: AppModel,
    store: MenuBarItemStore,
    coordinator: LayoutCoordinator,
    screens: @escaping () -> [BarScreen]
  ) {
    self.model = model
    self.store = store
    self.coordinator = coordinator
    self.screens = screens
  }

  public var isSwapped: Bool { layoutBeforeSwap != nil }

  public func refresh() {
    let all = screens()
    hasNotch = all.contains { $0.notch != nil }
    guard let screen = all.first else {
      blocked = []
      return
    }
    blocked = NotchGeometry.blockedItems(store.sections.shown, on: screen).filter { $0.baretoKind == nil }
  }

  /// Runs after the item list changes. Moves covered items out of the way when the user asked for it.
  public func itemsChanged() async {
    refresh()
    guard model.config.notch.hideBlockedAutomatically, !blocked.isEmpty, !isWorking, !isSwapped else { return }
    await hideBlockedItems()
  }

  public func hideBlockedItems() async {
    refresh()
    guard !blocked.isEmpty else { return }
    var layout = BarLayout(store.sections)
    // Appended in bar order at the right end of the hidden section, nearest to where they were.
    for item in blocked { layout.place(item.id, in: .hidden) }
    await apply(layout)
  }

  public func restoreSavedLayout() async {
    layoutBeforeSwap = nil
    let saved = model.config.activeProfile.layout
    guard !saved.isEmpty else {
      message = "No saved layout yet. Arrange your items in Menu Bar Layout first."
      return
    }
    await apply(saved)
  }

  /// Shows the hidden set and hides the shown set; a second call undoes it.
  public func swapShownAndHidden() async {
    if let original = layoutBeforeSwap {
      layoutBeforeSwap = nil
      await apply(original)
      return
    }
    let current = BarLayout(store.sections)
    let own = Set(store.items.filter { $0.baretoKind != nil }.map(\.id))
    // Bareto's own icon stays put, otherwise the swap would hide the way back.
    let swapped = BarLayout(
      shown: current.hidden + current.shown.filter(own.contains),
      hidden: current.shown.filter { !own.contains($0) },
      alwaysHidden: current.alwaysHidden
    )
    layoutBeforeSwap = current
    await apply(swapped)
  }

  private func apply(_ layout: BarLayout) async {
    guard !isWorking else { return }
    isWorking = true
    defer { isWorking = false }
    let result = await coordinator.apply(layout, newItemPlacement: model.config.general.newItemPlacement)
    store.refresh()
    refresh()
    message = result.failed.isEmpty ? nil : "\(result.failed.count) item(s) could not be moved."
  }
}
