import Combine
import Foundation

/// Backs the Layout pane: turns "put this item there" into moves on the real bar and keeps the
/// active profile in step with what the bar actually shows afterwards.
@MainActor
public final class LayoutEditorModel: ObservableObject {
  @Published public private(set) var isApplying = false
  @Published public private(set) var message: String?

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
    if result.failed.isEmpty {
      message = nil
    } else {
      let names = result.failed.map { id in store.items.first { $0.id == id }?.title ?? id.key }
      message =
        "Could not move \(names.joined(separator: ", ")). Hold ⌘ and drag it in the menu bar instead, then press Refresh."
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
