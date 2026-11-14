import AppKit
import Foundation

// Independently drawn vector artwork. Usage: swift generate-icon.swift OUTPUT_DIRECTORY
let output = URL(
  fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "Resources", isDirectory: true)
let iconset = output.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let fm = FileManager.default
try fm.createDirectory(at: output, withIntermediateDirectories: true)
if fm.fileExists(atPath: iconset.path) { try fm.removeItem(at: iconset) }
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
  CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r, g, b, a])!
}
func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
  CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}
func gradient(_ context: CGContext, path: CGPath, colors: [CGColor], from: CGPoint, to: CGPoint) {
  context.saveGState()
  context.addPath(path)
  context.clip()
  let value = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
  context.drawLinearGradient(
    value, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
  context.restoreGState()
}
func draw(_ size: Int) -> Data {
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  let c = NSGraphicsContext.current!.cgContext
  c.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
  c.setAllowsAntialiasing(true)

  // A soft system-style tile silhouette, with a graphite face and restrained bevel.
  let tile = rounded(CGRect(x: 76, y: 76, width: 872, height: 872), 204)
  c.saveGState()
  c.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: color(0, 0, 0, 0.32))
  c.setFillColor(color(0.09, 0.11, 0.15))
  c.addPath(tile)
  c.fillPath()
  c.restoreGState()
  gradient(
    c, path: tile,
    colors: [color(0.22, 0.25, 0.30), color(0.105, 0.125, 0.17), color(0.055, 0.065, 0.095)],
    from: CGPoint(x: 330, y: 960), to: CGPoint(x: 670, y: 90))
  c.saveGState()
  c.addPath(tile)
  c.clip()
  let halo = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
    colors: [color(0.32, 0.49, 0.62, 0.18), color(0.16, 0.22, 0.32, 0)] as CFArray,
    locations: [0, 1])!
  c.drawRadialGradient(
    halo, startCenter: CGPoint(x: 365, y: 720), startRadius: 0,
    endCenter: CGPoint(x: 430, y: 620), endRadius: 620, options: [])
  c.restoreGState()
  c.saveGState()
  c.addPath(tile)
  c.setLineWidth(2.5)
  c.setStrokeColor(color(0.77, 0.85, 0.95, 0.15))
  c.strokePath()
  c.restoreGState()

  // The short floating island is the signature: recessed black glass, no emoji or artwork.
  let island = rounded(CGRect(x: 367, y: 704, width: 290, height: 88), 44)
  c.saveGState()
  c.setShadow(offset: CGSize(width: 0, height: -5), blur: 12, color: color(0, 0, 0, 0.45))
  c.setFillColor(color(0.025, 0.035, 0.055))
  c.addPath(island)
  c.fillPath()
  c.restoreGState()
  gradient(
    c, path: island, colors: [color(0.025, 0.035, 0.055), color(0.075, 0.09, 0.12)],
    from: CGPoint(x: 512, y: 710), to: CGPoint(x: 512, y: 792))
  c.setLineWidth(2)
  c.setStrokeColor(color(0.70, 0.82, 0.98, 0.16))
  c.addPath(island)
  c.strokePath()

  // One continuous M ribbon, large enough to read as a clear silhouette at 16 px.
  let m = CGMutablePath()
  m.move(to: CGPoint(x: 294, y: 329))
  m.addLine(to: CGPoint(x: 294, y: 604))
  m.addCurve(
    to: CGPoint(x: 315, y: 614), control1: CGPoint(x: 294, y: 627),
    control2: CGPoint(x: 305, y: 627))
  m.addLine(to: CGPoint(x: 496, y: 447))
  m.addQuadCurve(to: CGPoint(x: 528, y: 447), control: CGPoint(x: 512, y: 432))
  m.addLine(to: CGPoint(x: 709, y: 614))
  m.addCurve(
    to: CGPoint(x: 730, y: 604), control1: CGPoint(x: 719, y: 627),
    control2: CGPoint(x: 730, y: 627))
  m.addLine(to: CGPoint(x: 730, y: 329))
  let ribbon = m.copy(strokingWithWidth: 96, lineCap: .round, lineJoin: .round, miterLimit: 2)
  c.saveGState()
  c.setShadow(
    offset: CGSize(width: 0, height: -13), blur: 24, color: color(0.005, 0.01, 0.025, 0.55))
  c.setFillColor(color(0.24, 0.63, 0.76))
  c.addPath(ribbon)
  c.fillPath()
  c.restoreGState()
  gradient(
    c, path: ribbon,
    colors: [color(0.35, 0.87, 0.91), color(0.61, 0.79, 0.98), color(0.76, 0.65, 0.96)],
    from: CGPoint(x: 250, y: 600), to: CGPoint(x: 778, y: 330))
  c.saveGState()
  c.addPath(ribbon)
  c.clip()
  let sheen = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
    colors: [color(1, 1, 1, 0.20), color(1, 1, 1, 0)] as CFArray, locations: [0, 1])!
  c.drawLinearGradient(
    sheen, start: CGPoint(x: 450, y: 660), end: CGPoint(x: 450, y: 450),
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
  c.restoreGState()
  NSGraphicsContext.restoreGraphicsState()
  return rep.representation(using: .png, properties: [:])!
}
for points in [16, 32, 128, 256, 512] {
  try draw(points).write(
    to: iconset.appendingPathComponent("icon_\(points)x\(points).png"), options: .atomic)
  try draw(points * 2).write(
    to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"), options: .atomic)
}
try draw(1024).write(to: output.appendingPathComponent("AppIcon-preview.png"), options: .atomic)
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = [
  "-c", "icns", iconset.path, "-o", output.appendingPathComponent("AppIcon.icns").path,
]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else { exit(process.terminationStatus) }
try fm.removeItem(at: iconset)
