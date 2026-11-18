import AppKit
import SwiftUI

/// Shows and hides the Shelf: the panel under the Bareto icon with every menu bar item in groups.
@MainActor
final class ShelfController {
  private let model: ShelfModel
  private let images: ItemImageProvider
  private let iconAnchorX: (BarScreen) -> CGFloat?
  private let refreshItems: () async -> Void
  private var panel: KeyablePanel?
  private var outsideClickMonitor: Any?

  init(
    model: ShelfModel,
    images: ItemImageProvider,
    iconAnchorX: @escaping (BarScreen) -> CGFloat?,
    refreshItems: @escaping () async -> Void
  ) {
    self.model = model
    self.images = images
    self.iconAnchorX = iconAnchorX
    self.refreshItems = refreshItems
  }

  var isVisible: Bool { panel?.isVisible ?? false }

  func toggle() {
    if isVisible { hide() } else { show() }
  }

  func show() {
    model.reload()
    let panel = panel ?? makePanel()
    self.panel = panel
    layout(panel)
    panel.orderFrontRegardless()
    panel.makeKey()
    installOutsideClickMonitor()
    // On screen at once with what is known; a fresh read and the pictures follow.
    Task {
      await refreshItems()
      model.reload()
      if let panel = self.panel, panel.isVisible { layout(panel) }
    }
  }

  func hide() {
    if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
    outsideClickMonitor = nil
    panel?.orderOut(nil)
  }

  private func makePanel() -> KeyablePanel {
    let panel = KeyablePanel(
      contentRect: .zero,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.level = .statusBar
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.hidesOnDeactivate = false
    panel.isMovable = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    panel.contentView = NSHostingView(rootView: ShelfView().environmentObject(model).environmentObject(images))
    panel.setAccessibilityLabel("Bareto Shelf")
    panel.onKey = { [weak self] event in
      guard event.keyCode == PanelKey.escape else { return false }
      self?.hide()
      return true
    }
    return panel
  }

  private func layout(_ panel: NSPanel) {
    guard let content = panel.contentView else { return }
    let size = content.fittingSize
    let screens = BarScreens.current()
    guard let screen = NotchGeometry.screen(containing: BarScreens.pointerLocation, in: screens) ?? screens.first
    else { return }
    let origin = SecondaryBarGeometry.origin(
      panelSize: size,
      screen: screen,
      placement: .underIcon,
      anchorX: iconAnchorX(screen)
    )
    panel.setFrame(BarScreens.flip(CGRect(origin: origin, size: size)), display: true)
  }

  private func installOutsideClickMonitor() {
    guard outsideClickMonitor == nil else { return }
    outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] _ in
      MainActor.assumeIsolated { self?.hide() }
    }
  }
}

struct ShelfView: View {
  @EnvironmentObject private var model: ShelfModel
  @EnvironmentObject private var images: ItemImageProvider
  static let columns = 6

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if model.sections.isEmpty {
        Text("No menu bar items found.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
      ForEach(model.sections) { section in
        VStack(alignment: .leading, spacing: 4) {
          if !section.title.isEmpty {
            Text(section.title)
              .font(.caption.weight(.semibold))
              .foregroundStyle(.secondary)
              .padding(.leading, 4)
          }
          let rows = ShelfLayout.rows(section.items, columns: Self.columns)
          ForEach(rows.indices, id: \.self) { row in
            HStack(spacing: 2) {
              ForEach(rows[row]) { item in icon(item) }
            }
          }
        }
      }
      Divider()
      Button {
        model.onEdit?()
      } label: {
        Label("Edit Items and Groups…", systemImage: "slider.horizontal.3")
          .font(.callout)
          .frame(maxWidth: .infinity, alignment: .leading)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .padding(.horizontal, 4)
    }
    .padding(10)
    .frame(minWidth: 190, alignment: .leading)
    .modifier(StyledPanelBackground(style: BarStyle(kind: .glass, cornerRadius: 12)))
    .padding(6)
  }

  private func icon(_ item: MenuBarItem) -> some View {
    Button {
      model.onOpen?(item)
    } label: {
      // The app's icon, not a picture of the menu bar item: cut out of the bar, an item brings a
      // square of the bar's colour with it, and next to app icons that looks like a mistake.
      Image(nsImage: NSRunningApplication(processIdentifier: item.pid)?.icon ?? images.image(for: item).image)
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(width: 26, height: 26)
        .padding(6)
        .contentShape(RoundedRectangle(cornerRadius: 7))
    }
    .buttonStyle(.plain)
    .help(item.title)
    .accessibilityLabel(item.title)
  }
}
