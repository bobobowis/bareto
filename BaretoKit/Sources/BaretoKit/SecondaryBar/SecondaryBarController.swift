import AppKit
import SwiftUI

/// A borderless panel that can take keyboard focus without activating Bareto, so the app the
/// user was working in stays frontmost.
final class KeyablePanel: NSPanel {
  var onKey: ((NSEvent) -> Bool)?

  override var canBecomeKey: Bool { true }

  override func keyDown(with event: NSEvent) {
    if onKey?(event) != true { super.keyDown(with: event) }
  }
}

enum PanelKey {
  static let leftArrow: UInt16 = 123
  static let rightArrow: UInt16 = 124
  static let downArrow: UInt16 = 125
  static let upArrow: UInt16 = 126
  static let returnKey: UInt16 = 36
  static let enter: UInt16 = 76
  static let escape: UInt16 = 53
  static let tab: UInt16 = 48
  static let space: UInt16 = 49
}

/// Shows and hides the Secondary Bar: the floating strip under the menu bar that lists the
/// menu bar items.
@MainActor
final class SecondaryBarController {
  private let model: SecondaryBarModel
  private let images: ItemImageProvider
  private let placement: () -> SecondaryBarPlacement
  private let iconAnchorX: (BarScreen) -> CGFloat?
  private let refreshItems: () async -> Void
  private var panel: KeyablePanel?
  private var outsideClickMonitor: Any?

  init(
    model: SecondaryBarModel,
    images: ItemImageProvider,
    placement: @escaping () -> SecondaryBarPlacement,
    iconAnchorX: @escaping (BarScreen) -> CGFloat?,
    refreshItems: @escaping () async -> Void
  ) {
    self.model = model
    self.images = images
    self.placement = placement
    self.iconAnchorX = iconAnchorX
    self.refreshItems = refreshItems
    model.onDismiss = { [weak self] in self?.hide() }
  }

  var isVisible: Bool { panel?.isVisible ?? false }

  var frame: CGRect? { panel.map { BarScreens.flip($0.frame) } }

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
    // The list is on screen at once with what is known; pictures and positions follow.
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
    panel.contentView = NSHostingView(
      rootView: SecondaryBarView().environmentObject(model).environmentObject(images)
    )
    panel.setAccessibilityLabel("Bareto Secondary Bar")
    panel.onKey = { [weak self] event in self?.handleKey(event) ?? false }
    return panel
  }

  private func layout(_ panel: NSPanel) {
    guard let content = panel.contentView else { return }
    let size = content.fittingSize
    let pointer = BarScreens.pointerLocation
    let screens = BarScreens.current()
    guard let screen = NotchGeometry.screen(containing: pointer, in: screens) ?? screens.first else { return }
    let origin = SecondaryBarGeometry.origin(
      panelSize: size,
      screen: screen,
      placement: placement(),
      anchorX: iconAnchorX(screen)
    )
    panel.setFrame(BarScreens.flip(CGRect(origin: origin, size: size)), display: true)
  }

  private func handleKey(_ event: NSEvent) -> Bool {
    switch event.keyCode {
    case PanelKey.leftArrow:
      model.moveSelection(by: -1)
    case PanelKey.rightArrow, PanelKey.tab:
      model.moveSelection(by: event.modifierFlags.contains(.shift) ? -1 : 1)
    case PanelKey.returnKey, PanelKey.enter, PanelKey.space, PanelKey.downArrow:
      Task { await model.activateSelected() }
    case PanelKey.escape:
      hide()
    default:
      return false
    }
    return true
  }

  private func installOutsideClickMonitor() {
    guard outsideClickMonitor == nil else { return }
    outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] _ in
      MainActor.assumeIsolated { self?.hide() }
    }
  }
}

struct SecondaryBarView: View {
  @EnvironmentObject private var model: SecondaryBarModel
  @EnvironmentObject private var images: ItemImageProvider

  var body: some View {
    HStack(spacing: 4) {
      if model.items.isEmpty {
        Text("No menu bar items found")
          .font(.callout)
          .foregroundStyle(.secondary)
          .padding(.horizontal, 10)
      } else {
        ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
          Button {
            Task { await model.activate(item) }
          } label: {
            Image(nsImage: images.image(for: item).image)
              .resizable()
              .aspectRatio(contentMode: .fit)
              .frame(height: 20)
              .frame(minWidth: 20)
              .padding(.horizontal, 7)
              .padding(.vertical, 5)
              .background(
                index == model.selectedIndex ? AnyShapeStyle(.tint.opacity(0.3)) : AnyShapeStyle(.clear),
                in: RoundedRectangle(cornerRadius: 7)
              )
          }
          .buttonStyle(.plain)
          .help(item.title)
          .accessibilityLabel(item.title)
          .accessibilityAddTraits(index == model.selectedIndex ? .isSelected : [])
        }
      }
    }
    .padding(6)
    .frame(minHeight: 36)
    .modifier(StyledPanelBackground(style: model.style()))
    .padding(6)
  }
}

/// The Secondary Bar's own theme, independent of the menu bar's.
struct StyledPanelBackground: ViewModifier {
  let style: BarStyle
  @Environment(\.colorScheme) private var colorScheme

  func body(content: Content) -> some View {
    let radius = style.cornerRadius > 0 ? style.cornerRadius : 12
    let outline = RoundedRectangle(cornerRadius: radius, style: .continuous)
    let colors = style.colors(dark: colorScheme == .dark)
    Group {
      switch style.kind {
      case .solid:
        content.background(Color(colors.tint), in: outline)
      case .gradient:
        content.background(
          LinearGradient(
            colors: [Color(colors.tint), Color(colors.secondary)], startPoint: .leading, endPoint: .trailing),
          in: outline
        )
      case .outline:
        content.background(.regularMaterial, in: outline)
      case .glass, .pills, .none:
        content.modifier(GlassBackground(cornerRadius: radius))
      }
    }
    .overlay {
      if style.borderWidth > 0 || style.kind == .outline {
        outline.strokeBorder(Color(colors.border), lineWidth: max(style.borderWidth, 1))
      }
    }
    .shadow(color: .black.opacity(style.shadow ? 0.3 : 0), radius: style.shadow ? 4 : 0, y: style.shadow ? 2 : 0)
  }
}

/// Liquid Glass on macOS 26 and later, the system material before that.
struct GlassBackground: ViewModifier {
  let cornerRadius: CGFloat

  func body(content: Content) -> some View {
    if #available(macOS 26.0, *) {
      content.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    } else {
      content.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
    }
  }
}
