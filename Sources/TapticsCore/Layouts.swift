import CoreGraphics

/// A block of cells on a grid laid over the screen. Rows count from the top.
struct GridArea: Equatable {
    var columns: Int
    var rows: Int
    var x: Int
    var y: Int
    var width = 1
    var height = 1

    func frame(in screen: CGRect) -> CGRect {
        // Rounding the edges, not the sizes, keeps neighbours touching when the screen does not divide evenly.
        let left = edge(x, of: columns, from: screen.minX, length: screen.width)
        let right = edge(x + width, of: columns, from: screen.minX, length: screen.width)
        let top = edge(y, of: rows, from: screen.minY, length: screen.height)
        let bottom = edge(y + height, of: rows, from: screen.minY, length: screen.height)
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    private func edge(_ line: Int, of count: Int, from origin: CGFloat, length: CGFloat) -> CGFloat {
        (origin + length * CGFloat(line) / CGFloat(count)).rounded()
    }
}

/// A place for one window. All frames have their origin at the top left, as the Accessibility API expects.
public enum Layout: String, CaseIterable, Codable, Sendable {
    case fill, roomy, fullHeight, centred, grow, shrink
    case halfLeft, halfRight, halfTop, halfBottom, halfMiddle
    case quarterTopLeft, quarterTopRight, quarterBottomLeft, quarterBottomRight
    case thirdLeft, thirdMiddle, thirdRight, twoThirdsLeft, twoThirdsRight
    case columnOne, columnTwo, columnThree, columnFour, threeColumnsLeft, threeColumnsRight
    case sixthTopLeft, sixthTopMiddle, sixthTopRight, sixthBottomLeft, sixthBottomMiddle, sixthBottomRight

    public static let groups: [(title: String, layouts: [Layout])] = [
        ("Whole screen", [.fill, .roomy, .fullHeight, .centred, .grow, .shrink]),
        ("In two", [.halfLeft, .halfRight, .halfTop, .halfBottom, .halfMiddle]),
        ("In quarters", [.quarterTopLeft, .quarterTopRight, .quarterBottomLeft, .quarterBottomRight]),
        ("In three columns", [.thirdLeft, .thirdMiddle, .thirdRight, .twoThirdsLeft, .twoThirdsRight]),
        ("In four columns", [.columnOne, .columnTwo, .columnThree, .columnFour, .threeColumnsLeft, .threeColumnsRight]),
        ("In six", [
            .sixthTopLeft, .sixthTopMiddle, .sixthTopRight, .sixthBottomLeft, .sixthBottomMiddle, .sixthBottomRight,
        ]),
    ]

    public var title: String {
        switch self {
        case .fill: "Fill the screen"
        case .roomy: "Nearly fill, with a margin"
        case .fullHeight: "Stretch to full height"
        case .centred: "Centre, same size"
        case .grow: "Grow a step"
        case .shrink: "Shrink a step"
        case .halfLeft: "Half, left"
        case .halfRight: "Half, right"
        case .halfTop: "Half, top"
        case .halfBottom: "Half, bottom"
        case .halfMiddle: "Half, middle"
        case .quarterTopLeft: "Quarter, top left"
        case .quarterTopRight: "Quarter, top right"
        case .quarterBottomLeft: "Quarter, bottom left"
        case .quarterBottomRight: "Quarter, bottom right"
        case .thirdLeft: "One third, left"
        case .thirdMiddle: "One third, middle"
        case .thirdRight: "One third, right"
        case .twoThirdsLeft: "Two thirds, left"
        case .twoThirdsRight: "Two thirds, right"
        case .columnOne: "Column 1 of 4"
        case .columnTwo: "Column 2 of 4"
        case .columnThree: "Column 3 of 4"
        case .columnFour: "Column 4 of 4"
        case .threeColumnsLeft: "Columns 1 to 3 of 4"
        case .threeColumnsRight: "Columns 2 to 4 of 4"
        case .sixthTopLeft: "Sixth, top left"
        case .sixthTopMiddle: "Sixth, top middle"
        case .sixthTopRight: "Sixth, top right"
        case .sixthBottomLeft: "Sixth, bottom left"
        case .sixthBottomMiddle: "Sixth, bottom middle"
        case .sixthBottomRight: "Sixth, bottom right"
        }
    }

    var area: GridArea? {
        switch self {
        case .fill: GridArea(columns: 1, rows: 1, x: 0, y: 0)
        case .halfLeft: GridArea(columns: 2, rows: 1, x: 0, y: 0)
        case .halfRight: GridArea(columns: 2, rows: 1, x: 1, y: 0)
        case .halfTop: GridArea(columns: 1, rows: 2, x: 0, y: 0)
        case .halfBottom: GridArea(columns: 1, rows: 2, x: 0, y: 1)
        case .halfMiddle: GridArea(columns: 4, rows: 1, x: 1, y: 0, width: 2)
        case .quarterTopLeft: GridArea(columns: 2, rows: 2, x: 0, y: 0)
        case .quarterTopRight: GridArea(columns: 2, rows: 2, x: 1, y: 0)
        case .quarterBottomLeft: GridArea(columns: 2, rows: 2, x: 0, y: 1)
        case .quarterBottomRight: GridArea(columns: 2, rows: 2, x: 1, y: 1)
        case .thirdLeft: GridArea(columns: 3, rows: 1, x: 0, y: 0)
        case .thirdMiddle: GridArea(columns: 3, rows: 1, x: 1, y: 0)
        case .thirdRight: GridArea(columns: 3, rows: 1, x: 2, y: 0)
        case .twoThirdsLeft: GridArea(columns: 3, rows: 1, x: 0, y: 0, width: 2)
        case .twoThirdsRight: GridArea(columns: 3, rows: 1, x: 1, y: 0, width: 2)
        case .columnOne: GridArea(columns: 4, rows: 1, x: 0, y: 0)
        case .columnTwo: GridArea(columns: 4, rows: 1, x: 1, y: 0)
        case .columnThree: GridArea(columns: 4, rows: 1, x: 2, y: 0)
        case .columnFour: GridArea(columns: 4, rows: 1, x: 3, y: 0)
        case .threeColumnsLeft: GridArea(columns: 4, rows: 1, x: 0, y: 0, width: 3)
        case .threeColumnsRight: GridArea(columns: 4, rows: 1, x: 1, y: 0, width: 3)
        case .sixthTopLeft: GridArea(columns: 3, rows: 2, x: 0, y: 0)
        case .sixthTopMiddle: GridArea(columns: 3, rows: 2, x: 1, y: 0)
        case .sixthTopRight: GridArea(columns: 3, rows: 2, x: 2, y: 0)
        case .sixthBottomLeft: GridArea(columns: 3, rows: 2, x: 0, y: 1)
        case .sixthBottomMiddle: GridArea(columns: 3, rows: 2, x: 1, y: 1)
        case .sixthBottomRight: GridArea(columns: 3, rows: 2, x: 2, y: 1)
        case .roomy, .fullHeight, .centred, .grow, .shrink: nil
        }
    }

    public func frame(for window: CGRect, in screen: CGRect) -> CGRect {
        if let area { return area.frame(in: screen) }
        switch self {
        case .roomy: return screen.insetBy(dx: screen.width / 16, dy: screen.height / 16).integral
        case .fullHeight: return CGRect(x: window.minX, y: screen.minY, width: window.width, height: screen.height)
        case .grow: return resized(window, by: 1, in: screen)
        case .shrink: return resized(window, by: -1, in: screen)
        default: return fitted(window.size, around: CGPoint(x: screen.midX, y: screen.midY), in: screen)
        }
    }

    private func resized(_ window: CGRect, by steps: CGFloat, in screen: CGRect) -> CGRect {
        let smallest = CGSize(width: screen.width / 8, height: screen.height / 8)
        let size = CGSize(
            width: max(window.width + steps * screen.width / 16, smallest.width),
            height: max(window.height + steps * screen.height / 16, smallest.height))
        return fitted(size, around: CGPoint(x: window.midX, y: window.midY), in: screen)
    }
}

/// A frame of the given size centred on a point, then moved and cut as little as needed to be fully on screen.
func fitted(_ size: CGSize, around centre: CGPoint, in screen: CGRect) -> CGRect {
    let width = min(size.width, screen.width).rounded(), height = min(size.height, screen.height).rounded()
    return CGRect(
        x: min(max(centre.x - width / 2, screen.minX), screen.maxX - width).rounded(),
        y: min(max(centre.y - height / 2, screen.minY), screen.maxY - height).rounded(),
        width: width, height: height)
}

public enum Arrangement {
    /// The most even grid that holds every window. The last row stretches, so no part of the screen stays empty.
    public static func tiled(_ count: Int, in screen: CGRect) -> [CGRect] {
        guard count > 0 else { return [] }
        let columns = Int(Double(count).squareRoot().rounded(.up))
        let rows = (count + columns - 1) / columns
        return (0..<count).map { index in
            let row = index / columns
            let inRow = row == rows - 1 ? count - row * columns : columns
            return GridArea(columns: inRow, rows: rows, x: index % columns, y: row).frame(in: screen)
        }
    }

    /// Overlapping windows, each one a step further down and right, sized so the last one still fits.
    public static func stacked(_ count: Int, in screen: CGRect) -> [CGRect] {
        guard count > 0 else { return [] }
        let gaps = CGFloat(max(count - 1, 1))
        let step = min(32, screen.width / 3 / gaps, screen.height / 3 / gaps)
        let size = CGSize(
            width: screen.width - step * CGFloat(count - 1), height: screen.height - step * CGFloat(count - 1))
        return (0..<count).map { index in
            CGRect(
                x: screen.minX + step * CGFloat(index), y: screen.minY + step * CGFloat(index),
                width: size.width, height: size.height)
        }
    }

    /// The same relative place and share of another screen.
    public static func carried(_ window: CGRect, from old: CGRect, to new: CGRect) -> CGRect {
        guard old.width > 0, old.height > 0 else { return new }
        let scaleX = new.width / old.width, scaleY = new.height / old.height
        let size = CGSize(width: window.width * scaleX, height: window.height * scaleY)
        let centre = CGPoint(
            x: new.minX + (window.midX - old.minX) * scaleX, y: new.minY + (window.midY - old.minY) * scaleY)
        return fitted(size, around: centre, in: new)
    }
}

public enum ScreenSpace {
    /// AppKit measures from the bottom of the main screen and Accessibility from its top. The conversion is its own inverse.
    public static func flipped(_ rect: CGRect, mainScreenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: mainScreenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// The screen that shows most of the window, or the nearest one when it is off every screen.
    public static func index(of window: CGRect, among screens: [CGRect]) -> Int? {
        screens.indices.max { a, b in
            let shared = (sharedArea(window, screens[a]), sharedArea(window, screens[b]))
            if shared.0 != shared.1 { return shared.0 < shared.1 }
            return gap(window, screens[a]) > gap(window, screens[b])
        }
    }

    private static func sharedArea(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let overlap = a.intersection(b)
        return overlap.isNull ? 0 : overlap.width * overlap.height
    }

    private static func gap(_ a: CGRect, _ b: CGRect) -> CGFloat { hypot(a.midX - b.midX, a.midY - b.midY) }
}
