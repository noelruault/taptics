// Draws Resources/AppIcon.icns. Run from the repository root: swift scripts/make-icon.swift
import AppKit

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}

func circle(x: CGFloat, y: CGFloat, radius: CGFloat) -> NSBezierPath {
    NSBezierPath(ovalIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
}

/// Everything is laid out on a 1024-point square and scaled down from there.
/// Two circles and one line: two touches of different weight resting on a surface.
func draw() {
    let tile = NSBezierPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: color(226, 74, 50), ending: color(250, 152, 58))!.draw(in: tile, angle: 90)

    let surface = NSBezierPath()
    surface.move(to: CGPoint(x: 250, y: 350))
    surface.line(to: CGPoint(x: 774, y: 350))
    surface.lineWidth = 64
    surface.lineCapStyle = .round
    color(74, 20, 24).setStroke()
    surface.stroke()

    // Both circles sit exactly on the line's top edge (y 382), and their sizes differ so they never read as a pair of eyes.
    let cream = color(255, 244, 228)
    cream.setFill()
    circle(x: 410, y: 542, radius: 160).fill()
    let light = circle(x: 690, y: 478, radius: 70)
    light.lineWidth = 52
    cream.setStroke()
    light.stroke()
}

func png(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    draw()
    return bitmap.representation(using: .png, properties: [:])!
}

let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try png(pixels: size).write(to: iconset.appending(path: "icon_\(size)x\(size).png"))
    try png(pixels: size * 2).write(to: iconset.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let iconutil = try Process.run(
    URL(filePath: "/usr/bin/iconutil"),
    arguments: ["--convert", "icns", "--output", "Resources/AppIcon.icns", iconset.path])
iconutil.waitUntilExit()
try FileManager.default.removeItem(at: iconset)
exit(iconutil.terminationStatus)
