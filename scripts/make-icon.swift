// Draws Bareto's app icon and writes an .iconset folder.
// Usage: swift scripts/make-icon.swift <output.iconset>   then   iconutil -c icns <output.iconset>
//
// The artwork is original. "Bareto" is slang for a small bar, so the icon is one seen from the
// front: a long counter with a row of stools.
import AppKit

func drawIcon(pixels: Int) -> NSBitmapImageRep {
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  let size = CGFloat(pixels)
  let unit = size / 1024

  // macOS icons sit on a tile inset from the canvas, with room for the shadow.
  let tile = NSRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit)
  let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185 * unit, yRadius: 185 * unit)

  NSGraphicsContext.saveGraphicsState()
  let shadow = NSShadow()
  shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
  shadow.shadowBlurRadius = 24 * unit
  shadow.shadowOffset = NSSize(width: 0, height: -10 * unit)
  shadow.set()
  NSColor.black.setFill()
  tilePath.fill()
  NSGraphicsContext.restoreGraphicsState()

  NSGradient(colors: [
    NSColor(calibratedRed: 0.11, green: 0.42, blue: 0.47, alpha: 1),
    NSColor(calibratedRed: 0.16, green: 0.19, blue: 0.45, alpha: 1),
  ])!.draw(in: tilePath, angle: -70)

  let light = NSColor.white
  let floorY = 300 * unit

  // The counter's front, a shade lighter than the wall behind it.
  let front = NSRect(x: 196 * unit, y: floorY, width: 632 * unit, height: 300 * unit)
  light.withAlphaComponent(0.16).setFill()
  NSBezierPath(roundedRect: front, xRadius: 18 * unit, yRadius: 18 * unit).fill()
  // A rail along its foot.
  light.withAlphaComponent(0.28).setFill()
  NSBezierPath(rect: NSRect(x: 196 * unit, y: floorY + 34 * unit, width: 632 * unit, height: 12 * unit)).fill()

  // The counter top: long, with a small overhang at both ends.
  let top = NSRect(x: 160 * unit, y: 590 * unit, width: 704 * unit, height: 62 * unit)
  light.withAlphaComponent(0.96).setFill()
  NSBezierPath(roundedRect: top, xRadius: 31 * unit, yRadius: 31 * unit).fill()

  // Four stools in front of it: seat, stem, footrest, base.
  for centerX in [292, 438, 586, 732] as [CGFloat] {
    let x = centerX * unit
    light.withAlphaComponent(0.96).setFill()
    let seat = NSRect(x: x - 56 * unit, y: 478 * unit, width: 112 * unit, height: 38 * unit)
    NSBezierPath(roundedRect: seat, xRadius: 19 * unit, yRadius: 19 * unit).fill()
    NSBezierPath(rect: NSRect(x: x - 9 * unit, y: floorY, width: 18 * unit, height: 180 * unit)).fill()
    let rest = NSRect(x: x - 34 * unit, y: 372 * unit, width: 68 * unit, height: 14 * unit)
    NSBezierPath(roundedRect: rest, xRadius: 7 * unit, yRadius: 7 * unit).fill()
    let base = NSRect(x: x - 46 * unit, y: floorY - 8 * unit, width: 92 * unit, height: 20 * unit)
    NSBezierPath(roundedRect: base, xRadius: 10 * unit, yRadius: 10 * unit).fill()
  }

  // Three things on the counter, as on a menu bar.
  for (centerX, height) in [(360, 70), (512, 96), (664, 70)] as [(CGFloat, CGFloat)] {
    let glass = NSRect(x: (centerX - 22) * unit, y: top.maxY, width: 44 * unit, height: height * unit)
    light.withAlphaComponent(0.55).setFill()
    NSBezierPath(roundedRect: glass, xRadius: 10 * unit, yRadius: 10 * unit).fill()
  }

  NSGraphicsContext.restoreGraphicsState()
  return rep
}

guard CommandLine.arguments.count == 2 else {
  FileHandle.standardError.write(Data("usage: make-icon.swift <output.iconset>\n".utf8))
  exit(2)
}
let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
  let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
  let png = drawIcon(pixels: points * scale).representation(using: .png, properties: [:])!
  try png.write(to: output.appendingPathComponent(name))
}
print("Wrote \(output.path)")
