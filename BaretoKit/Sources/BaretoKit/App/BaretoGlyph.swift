import AppKit

/// Bareto's mark for the menu bar: a bar counter seen from the front, with three stools.
/// ("Bareto" is slang for a small bar.) Drawn rather than taken from the system's symbols,
/// because there is no such symbol.
public enum BaretoGlyph {
  public static func image(pointSize: CGFloat = 16) -> NSImage {
    let image = NSImage(size: NSSize(width: pointSize * 1.25, height: pointSize), flipped: false) { rect in
      let unit = rect.height / 16
      NSColor.black.setFill()
      // The counter top, across the full width.
      let top = NSRect(x: 0.5 * unit, y: 11 * unit, width: rect.width - unit, height: 2.4 * unit)
      NSBezierPath(roundedRect: top, xRadius: 1.2 * unit, yRadius: 1.2 * unit).fill()
      // Three stools: seat, stem, base.
      for centerX in [0.22, 0.5, 0.78].map({ $0 * rect.width }) {
        let seat = NSRect(x: centerX - 2.1 * unit, y: 7.2 * unit, width: 4.2 * unit, height: 1.7 * unit)
        NSBezierPath(roundedRect: seat, xRadius: 0.85 * unit, yRadius: 0.85 * unit).fill()
        NSBezierPath(rect: NSRect(x: centerX - 0.55 * unit, y: 2 * unit, width: 1.1 * unit, height: 5.6 * unit)).fill()
        let base = NSRect(x: centerX - 1.9 * unit, y: 1.4 * unit, width: 3.8 * unit, height: 1.2 * unit)
        NSBezierPath(roundedRect: base, xRadius: 0.6 * unit, yRadius: 0.6 * unit).fill()
      }
      return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Bareto"
    return image
  }
}
