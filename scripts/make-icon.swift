// Draws Resources/AppIcon.icns. Run from the repository root: swift scripts/make-icon.swift
import AppKit

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}

/// Everything is laid out on a 1024-point square and scaled down from there.
func draw() {
    let tile = NSBezierPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: color(20, 60, 70), ending: color(38, 110, 112))!.draw(in: tile, angle: 90)

    let pad = CGRect(x: 232, y: 300, width: 560, height: 424)
    color(233, 240, 236).setFill()
    NSBezierPath(roundedRect: pad, xRadius: 64, yRadius: 64).fill()

    let touch = CGPoint(x: 600, y: 540)
    for (radius, alpha) in [(150.0, 0.18), (104.0, 0.35)] {
        color(232, 116, 70, alpha).setFill()
        NSBezierPath(ovalIn: CGRect(x: touch.x - radius, y: touch.y - radius, width: radius * 2, height: radius * 2)).fill()
    }
    color(232, 116, 70).setFill()
    NSBezierPath(ovalIn: CGRect(x: touch.x - 60, y: touch.y - 60, width: 120, height: 120)).fill()

    color(20, 60, 70, 0.25).setFill()
    NSBezierPath(roundedRect: CGRect(x: 292, y: 366, width: 120, height: 292), xRadius: 28, yRadius: 28).fill()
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
