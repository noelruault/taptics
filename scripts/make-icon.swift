// Draws Resources/AppIcon.icns. Run from the repository root: swift scripts/make-icon.swift
import AppKit

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}

func stroke(from start: CGPoint, to end: CGPoint, bulge: CGFloat = 0, width: CGFloat) {
    let path = NSBezierPath()
    path.move(to: start)
    path.curve(
        to: end,
        controlPoint1: CGPoint(x: start.x + (end.x - start.x) / 4, y: start.y + (end.y - start.y) / 4 + bulge),
        controlPoint2: CGPoint(x: end.x - (end.x - start.x) / 4, y: end.y - (end.y - start.y) / 4 + bulge))
    path.lineWidth = width
    path.lineCapStyle = .round
    path.stroke()
}

/// Everything is laid out on a 1024-point square and scaled down from there.
/// One fingertip seen from above, tapping: the nail is what makes the shape a finger at 16 pixels.
func draw() {
    let tile = NSBezierPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: color(226, 74, 50), ending: color(250, 152, 58))!.draw(in: tile, angle: 90)
    tile.addClip()

    // The finger is drawn pointing straight up with its tip centred on the origin, then tilted into the tile.
    let tilt = NSAffineTransform()
    tilt.translateX(by: 500, yBy: 520)
    tilt.rotate(byDegrees: 38)
    tilt.concat()

    color(255, 246, 232).setStroke()
    for degrees in [50.0, 90.0, 130.0] {
        let angle = degrees * .pi / 180
        stroke(
            from: CGPoint(x: 250 * cos(angle), y: 250 * sin(angle)), to: CGPoint(x: 330 * cos(angle), y: 330 * sin(angle)),
            width: 44)
    }

    color(120, 30, 10, 0.25).setFill()
    NSBezierPath(roundedRect: CGRect(x: -156, y: -1024, width: 360, height: 1180), xRadius: 180, yRadius: 180).fill()
    color(255, 242, 226).setFill()
    NSBezierPath(roundedRect: CGRect(x: -180, y: -1000, width: 360, height: 1180), xRadius: 180, yRadius: 180).fill()

    color(226, 190, 164).setStroke()
    stroke(from: CGPoint(x: -96, y: -380), to: CGPoint(x: 96, y: -380), bulge: 10, width: 20)
    stroke(from: CGPoint(x: -70, y: -436), to: CGPoint(x: 70, y: -436), bulge: 10, width: 20)

    let nail = NSBezierPath()
    nail.move(to: CGPoint(x: -120, y: -80))
    nail.line(to: CGPoint(x: -120, y: 22))
    nail.appendArc(withCenter: CGPoint(x: 0, y: 22), radius: 120, startAngle: 180, endAngle: 0, clockwise: true)
    nail.line(to: CGPoint(x: 120, y: -80))
    nail.curve(to: CGPoint(x: -120, y: -80), controlPoint1: CGPoint(x: 90, y: -150), controlPoint2: CGPoint(x: -90, y: -150))
    nail.close()
    color(255, 255, 255).setFill()
    nail.fill()
    nail.addClip()
    // The same outline shifted toward the knuckle leaves a white free edge at the tip.
    let towardKnuckle = AffineTransform(translationByX: 0, byY: -34)
    let bed = nail.copy() as! NSBezierPath
    bed.transform(using: towardKnuckle)
    color(244, 160, 138).setFill()
    bed.fill()
    color(252, 208, 190).setFill()
    NSBezierPath(ovalIn: CGRect(x: -74, y: -170, width: 148, height: 120)).fill()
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
