import AppKit

public enum WidgetGraphics {
  /// A small line chart of the recent values (0…1), drawn as a template image.
  public static func sparkline(_ history: [Double], size: NSSize = NSSize(width: 34, height: 14)) -> NSImage {
    let image = NSImage(size: size, flipped: false) { rect in
      guard history.count > 1 else { return true }
      let path = NSBezierPath()
      for (index, value) in history.enumerated() {
        let x = rect.width * CGFloat(index) / CGFloat(history.count - 1)
        let y = 1 + (rect.height - 2) * CGFloat(min(max(value, 0), 1))
        if index == 0 { path.move(to: NSPoint(x: x, y: y)) } else { path.line(to: NSPoint(x: x, y: y)) }
      }
      path.lineWidth = 1.5
      path.lineJoinStyle = .round
      NSColor.black.setStroke()
      path.stroke()
      return true
    }
    image.isTemplate = true
    return image
  }

  /// A progress ring filled to `fraction` (0…1), drawn as a template image.
  public static func ring(_ fraction: Double, diameter: CGFloat = 16) -> NSImage {
    let image = NSImage(size: NSSize(width: diameter, height: diameter), flipped: false) { rect in
      let center = NSPoint(x: rect.midX, y: rect.midY)
      let radius = diameter / 2 - 2
      let track = NSBezierPath()
      track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
      track.lineWidth = 2.5
      NSColor.black.withAlphaComponent(0.25).setStroke()
      track.stroke()
      let clamped = CGFloat(min(max(fraction, 0), 1))
      guard clamped > 0 else { return true }
      let arc = NSBezierPath()
      arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 360 * clamped, clockwise: true)
      arc.lineWidth = 2.5
      arc.lineCapStyle = .round
      NSColor.black.setStroke()
      arc.stroke()
      return true
    }
    image.isTemplate = true
    return image
  }
}

/// Puts the user's widgets in the menu bar and keeps them fresh.
///
/// Each widget has one timer at its own refresh interval. A widget is a live readout, so
/// sampling on a timer is the feature itself; with no widgets configured nothing runs.
@MainActor
final class WidgetController: NSObject {
  private struct Live {
    var widget: Widget
    var item: NSStatusItem
    var timer: Timer?
    var history: [Double] = []
    var text = ""
  }

  private var live: [UUID: Live] = [:]
  private let sampler: any WidgetSampling
  private static let historyLength = 24

  init(sampler: any WidgetSampling) { self.sampler = sampler }

  /// What each widget currently shows, for diagnostics.
  var currentTexts: [String: String] {
    Dictionary(uniqueKeysWithValues: live.values.map { ($0.widget.name, $0.text) })
  }

  func sync(_ widgets: [Widget]) {
    let wanted = Set(widgets.map(\.id))
    for (id, entry) in live where !wanted.contains(id) {
      entry.timer?.invalidate()
      NSStatusBar.system.removeStatusItem(entry.item)
      live[id] = nil
    }
    for widget in widgets {
      if var entry = live[widget.id] {
        guard entry.widget != widget else { continue }
        let intervalChanged = entry.widget.refresh != widget.refresh
        entry.widget = widget
        live[widget.id] = entry
        if intervalChanged { startTimer(for: widget.id) }
      } else {
        let key = "widget.\(widget.id.uuidString)"
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "\(BaretoItems.bundleID).\(key)"
        item.behavior = []
        item.button?.setAccessibilityIdentifier(key)
        item.button?.target = self
        item.button?.action = #selector(clicked(_:))
        live[widget.id] = Live(widget: widget, item: item)
        startTimer(for: widget.id)
      }
      Task { await refresh(widget.id) }
    }
  }

  private func startTimer(for id: UUID) {
    guard var entry = live[id] else { return }
    entry.timer?.invalidate()
    let interval = max(entry.widget.refresh, Widget.minimumRefresh)
    let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
      Task { @MainActor in await self?.refresh(id) }
    }
    timer.tolerance = interval / 5
    entry.timer = timer
    live[id] = entry
  }

  func refresh(_ id: UUID) async {
    guard let widget = live[id]?.widget else { return }
    let values = await sampler.values(for: widget.source)
    // The widget may have been edited or removed while the sample was being taken.
    guard var entry = live[id], entry.widget.source == widget.source else { return }
    let text = WidgetTemplate.render(entry.widget.template, values: values)
    entry.text = text
    if let token = entry.widget.gaugeToken, let value = values[token].flatMap(Double.init) {
      entry.history.append(value / 100)
      if entry.history.count > Self.historyLength { entry.history.removeFirst() }
    }
    live[id] = entry
    render(entry)
  }

  private func render(_ entry: Live) {
    guard let button = entry.item.button else { return }
    let widget = entry.widget
    button.setAccessibilityLabel("\(widget.name): \(entry.text)")
    button.toolTip = widget.name
    switch widget.display {
    case .text:
      button.title = entry.text
      button.image =
        widget.symbol.isEmpty ? nil : NSImage(systemSymbolName: widget.symbol, accessibilityDescription: widget.name)
      button.image?.isTemplate = true
      button.imagePosition = entry.text.isEmpty ? .imageOnly : .imageLeading
    case .sparkline:
      button.title = entry.text
      button.image = WidgetGraphics.sparkline(entry.history)
      button.imagePosition = entry.text.isEmpty ? .imageOnly : .imageLeading
    case .ring:
      button.title = entry.text
      button.image = WidgetGraphics.ring(entry.history.last ?? 0)
      button.imagePosition = entry.text.isEmpty ? .imageOnly : .imageLeading
    }
    // Digits change width as they tick; fixed-width digits stop the neighbours from jiggling.
    button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize(for: .small) + 1, weight: .regular)
  }

  @objc private func clicked(_ sender: NSStatusBarButton) {
    guard let entry = live.values.first(where: { $0.item.button === sender }) else { return }
    perform(entry.widget.clickAction, from: entry.item)
  }

  private func perform(_ action: WidgetAction, from item: NSStatusItem) {
    switch action {
    case .none:
      break
    case .openApp(let bundleID):
      if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
      }
    case .openURL(let string):
      if let url = URL(string: string) { NSWorkspace.shared.open(url) }
    case .runScript(let command):
      Task { _ = await ScriptRunner.run(command, timeout: 60) }
    case .runShortcut(let name):
      Task { _ = await ScriptRunner.run("/usr/bin/shortcuts run \(Self.shellQuoted(name))", timeout: 120) }
    case .scriptMenu(let command):
      Task {
        let output = await ScriptRunner.run(command)
        showMenu(ScriptMenuParser.parse(output.output), from: item)
      }
    }
  }

  static func shellQuoted(_ text: String) -> String {
    "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
  }

  private func showMenu(_ output: ScriptMenuOutput, from item: NSStatusItem) {
    let menu = NSMenu()
    for entry in output.entries {
      if entry.isSeparator {
        menu.addItem(.separator())
        continue
      }
      let menuItem = NSMenuItem(title: entry.title, action: nil, keyEquivalent: "")
      if entry.action != .none {
        menuItem.action = #selector(menuEntryChosen(_:))
        menuItem.target = self
        menuItem.representedObject = MenuActionBox(entry.action)
      }
      menu.addItem(menuItem)
    }
    if menu.items.isEmpty {
      menu.addItem(NSMenuItem(title: "The script printed no menu", action: nil, keyEquivalent: ""))
    }
    guard let button = item.button else { return }
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
  }

  @objc private func menuEntryChosen(_ sender: NSMenuItem) {
    guard let action = (sender.representedObject as? MenuActionBox)?.action else { return }
    switch action {
    case .none: break
    case .open(let string):
      if let url = URL(string: string) { NSWorkspace.shared.open(url) }
    case .shell(let command):
      Task { _ = await ScriptRunner.run(command, timeout: 60) }
    }
  }

  private final class MenuActionBox: NSObject {
    let action: ScriptMenuEntry.Action

    init(_ action: ScriptMenuEntry.Action) { self.action = action }
  }
}
