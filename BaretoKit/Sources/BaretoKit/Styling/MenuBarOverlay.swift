import AppKit
import SwiftUI

extension Color {
  init(_ rgba: RGBA) {
    self.init(.sRGB, red: rgba.red, green: rgba.green, blue: rgba.blue, opacity: rgba.alpha)
  }
}

extension RGBA {
  init(_ color: Color) {
    let converted = NSColor(color).usingColorSpace(.sRGB) ?? .black
    self.init(
      red: Double(converted.redComponent),
      green: Double(converted.greenComponent),
      blue: Double(converted.blueComponent),
      alpha: Double(converted.alphaComponent)
    )
  }
}

/// Draws a list of style shapes. Used by the overlay behind the real menu bar and by the
/// preview in Settings, so what the user sees while editing is what the bar gets.
struct StyleShapesView: View {
  let shapes: [StyleShape]

  var body: some View {
    ZStack(alignment: .topLeading) {
      ForEach(Array(shapes.enumerated()), id: \.offset) { _, shape in
        let outline = RoundedRectangle(cornerRadius: shape.cornerRadius, style: .continuous)
        fill(shape, in: outline)
          .overlay {
            if let stroke = shape.stroke, shape.strokeWidth > 0 {
              outline.strokeBorder(Color(stroke), lineWidth: shape.strokeWidth)
            }
          }
          .shadow(color: .black.opacity(shape.shadow ? 0.3 : 0), radius: shape.shadow ? 3 : 0, y: shape.shadow ? 1 : 0)
          .frame(width: shape.rect.width, height: shape.rect.height)
          .offset(x: shape.rect.minX, y: shape.rect.minY)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .accessibilityHidden(true)
  }

  @ViewBuilder
  private func fill(_ shape: StyleShape, in outline: RoundedRectangle) -> some View {
    switch shape.fill {
    case .none:
      Color.clear
    case .solid(let color):
      outline.fill(Color(color))
    case .gradient(let start, let end):
      outline.fill(LinearGradient(colors: [Color(start), Color(end)], startPoint: .leading, endPoint: .trailing))
    case .glass(let tint):
      if #available(macOS 26.0, *) {
        Color.clear.glassEffect(.regular.tint(Color(tint)), in: outline)
      } else {
        outline.fill(.regularMaterial).overlay(outline.fill(Color(tint).opacity(0.35)))
      }
    }
  }
}

@MainActor
final class OverlayModel: ObservableObject {
  @Published var style = BarStyle()
  @Published var itemFrames: [CGRect] = []
}

private struct OverlayContent: View {
  @ObservedObject var model: OverlayModel
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    GeometryReader { proxy in
      StyleShapesView(
        shapes: BarStyleGeometry.shapes(
          for: model.style,
          barSize: proxy.size,
          itemFrames: model.itemFrames,
          dark: colorScheme == .dark
        )
      )
    }
  }
}

/// Restyles the menu bar by drawing behind it. One click-through window per display sits just
/// under the menu bar's window level, so the system's own text and icons stay on top.
///
/// With the system-default style there are no overlay windows at all.
@MainActor
final class MenuBarOverlayController {
  private var windows: [(window: NSWindow, model: OverlayModel, screen: BarScreen)] = []
  private var style = BarStyle()
  private var bars: [DisplayBar] = []

  var windowCount: Int { windows.count }

  func update(style: BarStyle, bars: [DisplayBar]) {
    self.style = style
    self.bars = bars
    rebuild()
  }

  func screensChanged() { rebuild() }

  private func rebuild() {
    let screens = style.kind == .none ? [] : BarScreens.current()
    if screens != windows.map(\.screen) {
      windows.forEach { $0.window.orderOut(nil) }
      windows = screens.map { screen in
        let model = OverlayModel()
        return (makeWindow(for: screen, model: model), model, screen)
      }
    }
    for entry in windows {
      entry.model.style = style
      entry.model.itemFrames = itemFrames(on: entry.screen)
    }
  }

  private func itemFrames(on screen: BarScreen) -> [CGRect] {
    guard
      let bar = bars.first(where: { abs($0.frame.minX - screen.frame.minX) < 1 && $0.frame.intersects(screen.frame) })
    else { return [] }
    return bar.items
      .filter { $0.isOnScreen && !isDivider($0) }
      .map { $0.frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY) }
  }

  private func isDivider(_ item: RawMenuItem) -> Bool {
    guard item.bundleID == BaretoItems.bundleID, let identifier = item.identifier else { return false }
    let kind = BaretoItems.kind(forKey: identifier)
    return kind == .hiddenDivider || kind == .alwaysHiddenDivider || kind == .filler
  }

  private func makeWindow(for screen: BarScreen, model: OverlayModel) -> NSWindow {
    let window = UnconstrainedWindow(
      contentRect: BarScreens.flip(screen.barRect),
      styleMask: .borderless,
      backing: .buffered,
      defer: false
    )
    // One below the menu bar's own window level.
    window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) - 1)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = false
    window.ignoresMouseEvents = true
    window.isReleasedWhenClosed = false
    // Not a full-screen auxiliary window, so it stays out of other apps' full-screen spaces,
    // where there is no menu bar to restyle.
    window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    window.contentView = NSHostingView(rootView: OverlayContent(model: model))
    window.setAccessibilityLabel("Bareto menu bar style")
    window.setFrame(BarScreens.flip(screen.barRect), display: true)
    window.orderFrontRegardless()
    return window
  }
}

/// AppKit pushes a window that overlaps the menu bar down below it. The overlay belongs exactly
/// there, so it opts out.
private final class UnconstrainedWindow: NSWindow {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
