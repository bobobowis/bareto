// Draws Bareto's app icon and writes an .iconset folder.
// Usage: swift scripts/make-icon.swift <output.iconset>   then   iconutil -c icns <output.iconset>
//
// The artwork is original: a rounded tile with a menu bar strip, three items in view and
// two more fading out behind a divider.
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

  // The menu bar strip.
  let bar = NSRect(x: 180 * unit, y: 560 * unit, width: 664 * unit, height: 150 * unit)
  let barPath = NSBezierPath(roundedRect: bar, xRadius: 75 * unit, yRadius: 75 * unit)
  NSColor.white.withAlphaComponent(0.94).setFill()
  barPath.fill()

  let ink = NSColor(calibratedRed: 0.13, green: 0.20, blue: 0.40, alpha: 1)
  let dotSize = 62 * unit
  let centerY = bar.midY - dotSize / 2
  // Right to left: three items in view, the divider, two items fading away.
  let positions: [(x: CGFloat, alpha: CGFloat)] = [(742, 1), (648, 1), (554, 1), (384, 0.38), (290, 0.16)]
  for position in positions {
    ink.withAlphaComponent(position.alpha).setFill()
    NSBezierPath(ovalIn: NSRect(x: position.x * unit, y: centerY, width: dotSize, height: dotSize)).fill()
  }
  let divider = NSBezierPath()
  divider.move(to: NSPoint(x: 492 * unit, y: bar.midY + 34 * unit))
  divider.line(to: NSPoint(x: 492 * unit, y: bar.midY - 34 * unit))
  divider.lineWidth = 14 * unit
  divider.lineCapStyle = .round
  ink.withAlphaComponent(0.55).setStroke()
  divider.stroke()

  // The strip below: where the hidden items wait.
  let shelf = NSRect(x: 300 * unit, y: 330 * unit, width: 424 * unit, height: 120 * unit)
  let shelfPath = NSBezierPath(roundedRect: shelf, xRadius: 60 * unit, yRadius: 60 * unit)
  NSColor.white.withAlphaComponent(0.22).setFill()
  shelfPath.fill()
  for x in [372, 481, 590] as [CGFloat] {
    NSColor.white.withAlphaComponent(0.85).setFill()
    NSBezierPath(ovalIn: NSRect(x: x * unit, y: shelf.midY - dotSize / 2, width: dotSize, height: dotSize)).fill()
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
