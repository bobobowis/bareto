import Combine
import Foundation

/// Backs the Layout pane: turns "put this item there" into moves on the real bar and keeps the
/// active profile in step with what the bar actually shows afterwards.
@MainActor
public final class LayoutEditorModel: ObservableObject {
  @Published public private(set) var isApplying = false
  @Published public private(set) var message: String?
  /// True when the last failure cannot be retried away on this display, so the notice offers
  /// the way out (the Shelf) right there instead of a retry.
  @Published public private(set) var messageOffersShelf = false

  /// Stops taking items out of the bar. The Shelf then lists every item and nothing is moved.
  public func useShelfInstead() {
    model.config.shelf.hidesItems = false
    message = nil
    messageOffersShelf = false
  }

  private let model: AppModel
  private let store: MenuBarItemStore
  private let coordinator: LayoutCoordinator
  public let images: ItemImageProvider

  public init(model: AppModel, store: MenuBarItemStore, coordinator: LayoutCoordinator, images: ItemImageProvider) {
    self.model = model
    self.store = store
    self.coordinator = coordinator
    self.images = images
  }

  public var layout: BarLayout { BarLayout(store.sections) }

  public func items(in section: MenuBarSection) -> [MenuBarItem] {
    store.sections.items(in: section).filter { $0.baretoKind != .appIcon || section == .shown }
  }

  public func refresh() async {
    store.refresh()
    await images.refresh(store.items)
  }

  public func move(_ id: MenuItemID, to section: MenuBarSection, at index: Int? = nil) async {
    var wanted = layout
    wanted.place(id, in: section, at: index)
    await apply(wanted)
  }

  /// Moves an item one place left or right within its section.
  public func nudge(_ id: MenuItemID, by offset: Int) async {
    let current = layout
    guard let section = current.section(of: id), let index = current.items(in: section).firstIndex(of: id)
    else { return }
    var wanted = current
    wanted.place(id, in: section, at: index + offset)
    await apply(wanted)
  }

  public func apply(_ wanted: BarLayout) async {
    guard !isApplying, wanted != layout else { return }
    isApplying = true
    defer { isApplying = false }
    let result = await coordinator.apply(wanted, newItemPlacement: model.config.general.newItemPlacement)
    store.refresh()
    saveCurrentLayout()
    messageOffersShelf = !result.outOfReach.isEmpty
    if result.failed.isEmpty {
      message = nil
    } else {
      func names(_ ids: [MenuItemID]) -> String {
        ids.map { id in store.items.first { $0.id == id }?.title ?? id.key }.joined(separator: ", ")
      }
      if result.outOfReach.isEmpty {
        message =
          "Could not move \(names(result.failed)). Bareto moves an item by dragging it, which needs the mouse and keyboard left alone for a moment. Try again and let go."
      } else {
        // Seen on a notched 1512 point display: 12 of 19 items fit, the rest could not be moved.
        message =
          "Could not move \(names(result.outOfReach)). This screen's menu bar has no room for all your items at once, so macOS keeps these out of it, where nothing can move them. It works on a wider display. On this one, use the Shelf: it lists every item in your groups and moves nothing."
      }
    }
    await images.refresh(store.items)
  }

  /// Records the bar as it stands into the active profile.
  public func saveCurrentLayout() {
    let current = layout
    guard !current.isEmpty, model.config.activeProfile.layout != current else { return }
    model.config.activeProfile.layout = current
  }

  public func options(for id: MenuItemID) -> ItemOptions { model.config.options(for: id) }

  public func setOptions(_ options: ItemOptions) { model.config.setOptions(options) }
}
