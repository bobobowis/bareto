import AppKit

/// Keeps Bareto's spacer and group status items in step with the config.
@MainActor
final class OwnItemsController: NSObject {
  private var spacers: [UUID: NSStatusItem] = [:]
  private var groups: [UUID: NSStatusItem] = [:]
  private var groupDefinitions: [UUID: ItemGroup] = [:]
  var onGroupClicked: ((ItemGroup) -> Void)?

  var counts: (spacers: Int, groups: Int) { (spacers.count, groups.count) }

  func sync(spacers wanted: [SpacerItem]) {
    let wantedIDs = Set(wanted.map(\.id))
    for (id, item) in spacers where !wantedIDs.contains(id) {
      NSStatusBar.system.removeStatusItem(item)
      spacers[id] = nil
    }
    for spacer in wanted {
      let item = spacers[spacer.id] ?? makeItem(key: "spacer.\(spacer.id.uuidString)")
      spacers[spacer.id] = item
      configure(item, for: spacer)
    }
  }

  func sync(groups wanted: [ItemGroup]) {
    let wantedIDs = Set(wanted.map(\.id))
    for (id, item) in groups where !wantedIDs.contains(id) {
      NSStatusBar.system.removeStatusItem(item)
      groups[id] = nil
      groupDefinitions[id] = nil
    }
    for group in wanted {
      let item = groups[group.id] ?? makeItem(key: "group.\(group.id.uuidString)")
      groups[group.id] = item
      groupDefinitions[group.id] = group
      guard let button = item.button else { continue }
      button.image =
        NSImage(systemSymbolName: group.symbol, accessibilityDescription: group.name)
        ?? NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: group.name)
      button.image?.isTemplate = true
      button.toolTip = group.name
      button.target = self
      button.action = #selector(groupClicked(_:))
    }
  }

  private func makeItem(key: String) -> NSStatusItem {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.autosaveName = "\(BaretoItems.bundleID).\(key)"
    item.behavior = []
    item.button?.setAccessibilityIdentifier(key)
    return item
  }

  private func configure(_ item: NSStatusItem, for spacer: SpacerItem) {
    guard let button = item.button else { return }
    button.title = spacer.label
    button.image =
      spacer.symbol.isEmpty ? nil : NSImage(systemSymbolName: spacer.symbol, accessibilityDescription: spacer.label)
    button.image?.isTemplate = true
    button.imagePosition = spacer.label.isEmpty ? .imageOnly : .imageLeading
    // A blank spacer is exactly as wide as asked; one with content grows to fit it.
    item.length = spacer.isBlank ? max(spacer.width, 1) : NSStatusItem.variableLength
    button.setAccessibilityLabel(spacer.isBlank ? "Spacer" : spacer.label)
  }

  @objc private func groupClicked(_ sender: NSStatusBarButton) {
    guard let id = groups.first(where: { $0.value.button === sender })?.key, let group = groupDefinitions[id]
    else { return }
    onGroupClicked?(group)
  }
}
