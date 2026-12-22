// Draws Resources/AppIcon.icns. Run from the repository root: swift scripts/make-icon.swift
import AppKit

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}

func circle(x: CGFloat, y: CGFloat, radius: CGFloat) -> NSBezierPath {
    NSBezierPath(ovalIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
}

/// Everything is laid out on a 1024-point square and scaled down from there.
/// A trackpad as a grid of dots that swell and heat up around one touch.
func draw() {
    let tile = NSBezierPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: color(13, 10, 34), ending: color(29, 23, 64))!.draw(in: tile, angle: 90)

    let heat = NSGradient(colors: [color(74, 62, 150), color(255, 92, 72), color(255, 226, 150)])!
    let touch = CGPoint(x: 585, y: 579)
    let spread: CGFloat = 178
    for x in stride(from: CGFloat(182), through: 842, by: 110) {
        for y in stride(from: CGFloat(182), through: 842, by: 110) {
            let distance = hypot(x - touch.x, y - touch.y)
            let pressure = exp(-distance * distance / (2 * spread * spread))
            heat.interpolatedColor(atLocation: pressure).setFill()
            circle(x: x, y: y, radius: 13 + 44 * pressure).fill()
        }
    }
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
