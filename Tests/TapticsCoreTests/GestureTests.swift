import CoreGraphics
import Testing

@testable import TapticsCore

private let surface = CGSize(width: 150, height: 100)

/// Plays finger positions, given in millimetres, as frames 10 ms apart.
private struct Trackpad {
    var recognizer = GestureRecognizer(surface: surface)
    var time = 0.0

    mutating func show(_ fingers: [Int32: CGPoint], for duration: Double = 0.01) -> [Gesture] {
        var found: [Gesture] = []
        for _ in 0..<max(1, Int((duration / 0.01).rounded())) {
            time += 0.01
            let contacts = fingers.map {
                TouchFrame.Contact(id: $0.key, position: CGPoint(x: $0.value.x / surface.width, y: $0.value.y / surface.height))
            }
            if let gesture = recognizer.feed(TouchFrame(contacts: contacts, time: time)) { found.append(gesture) }
        }
        return found
    }

    mutating func lift() -> [Gesture] { show([:]) }

    mutating func tap(_ points: [CGPoint], for duration: Double = 0.1) -> [Gesture] {
        show(hand(points), for: duration) + lift()
    }

    mutating func drag(_ points: [CGPoint], by offset: CGVector, for duration: Double = 0.2) -> [Gesture] {
        let steps = Int(duration / 0.01)
        var found: [Gesture] = []
        for step in 0...steps {
            let share = CGFloat(step) / CGFloat(steps)
            found += show(hand(points.map { CGPoint(x: $0.x + offset.dx * share, y: $0.y + offset.dy * share) }))
        }
        return found + lift()
    }
}

private func hand(_ points: [CGPoint]) -> [Int32: CGPoint] {
    Dictionary(uniqueKeysWithValues: points.enumerated().map { (Int32($0.offset + 1), $0.element) })
}

private func fingers(_ count: Int) -> [CGPoint] {
    (0..<count).map { CGPoint(x: 40 + CGFloat($0) * 15, y: 50) }
}

@Suite struct TapTests {
    @Test(arguments: 1...6) func countsFingersAndLeavesOneTwoAndSixAlone(count: Int) {
        var trackpad = Trackpad()
        #expect(trackpad.tap(fingers(count)) == ((3...5).contains(count) ? [.tap(fingers: count)] : []))
    }

    @Test func fingersMayLandAndLiftOneByOne() {
        var trackpad = Trackpad()
        let all = hand(fingers(4))
        var found: [Gesture] = []
        for visible in [[1], [1, 2, 3], [1, 2, 3, 4], [2, 4], [4]] {
            found += trackpad.show(all.filter { visible.contains(Int($0.key)) }, for: 0.02)
        }
        found += trackpad.lift()
        #expect(found == [.tap(fingers: 4)])
    }

    @Test func longPressIsNotATap() {
        var trackpad = Trackpad()
        #expect(trackpad.tap(fingers(3), for: 0.5) == [])
    }

    @Test func shortMovementIsNeitherTapNorSwipe() {
        var trackpad = Trackpad()
        #expect(trackpad.drag(fingers(3), by: CGVector(dx: 8, dy: 0)) == [])
    }

    @Test func movingAndComingBackIsNotATap() {
        var trackpad = Trackpad()
        _ = trackpad.show(hand(fingers(3)), for: 0.05)
        _ = trackpad.show(hand(fingers(3).map { CGPoint(x: $0.x + 10, y: $0.y) }), for: 0.05)
        _ = trackpad.show(hand(fingers(3)), for: 0.05)
        #expect(trackpad.lift() == [])
    }

    @Test func fingerLandingTwiceSpoilsTheTap() {
        var trackpad = Trackpad()
        let all = hand(fingers(3))
        _ = trackpad.show(all, for: 0.05)
        _ = trackpad.show(all.filter { $0.key != 3 }, for: 0.05)
        _ = trackpad.show(all, for: 0.05)
        #expect(trackpad.lift() == [])
    }

    @Test func gesturesInARowDoNotAffectEachOther() {
        var trackpad = Trackpad()
        #expect(trackpad.tap(fingers(4)) == [.tap(fingers: 4)])
        #expect(trackpad.lift() == [])
        #expect(trackpad.tap(fingers(3)) == [.tap(fingers: 3)])
    }

    @Test(arguments: [
        (CGPoint(x: 5, y: 95), Corner.topLeft), (CGPoint(x: 145, y: 95), .topRight),
        (CGPoint(x: 5, y: 5), .bottomLeft), (CGPoint(x: 145, y: 5), .bottomRight),
    ]) func oneFingerTapsInACorner(point: CGPoint, corner: Corner) {
        var trackpad = Trackpad()
        #expect(trackpad.tap([point]) == [.cornerTap(corner)])
    }

    @Test(arguments: [CGPoint(x: 5, y: 50), CGPoint(x: 75, y: 95), CGPoint(x: 20, y: 80)])
    func oneFingerOutsideTheCornersDoesNothing(point: CGPoint) {
        var trackpad = Trackpad()
        #expect(trackpad.tap([point]) == [])
    }
}

@Suite struct SwipeTests {
    @Test(arguments: [
        (CGVector(dx: -30, dy: 0), Direction.left), (CGVector(dx: 30, dy: 5), .right),
        (CGVector(dx: 5, dy: 30), .up), (CGVector(dx: 0, dy: -30), .down),
    ]) func followsTheMainAxis(offset: CGVector, direction: Direction) {
        var trackpad = Trackpad()
        #expect(trackpad.drag(fingers(3), by: offset) == [.swipe(fingers: 3, direction)])
    }

    @Test(arguments: 1...2) func scrollingAndPointingAreNotSwipes(count: Int) {
        var trackpad = Trackpad()
        #expect(trackpad.drag(fingers(count), by: CGVector(dx: 0, dy: 40)) == [])
    }

    @Test func diagonalAndSlowMovementsDoNothing() {
        var trackpad = Trackpad()
        #expect(trackpad.drag(fingers(3), by: CGVector(dx: 30, dy: 30)) == [])
        #expect(trackpad.drag(fingers(3), by: CGVector(dx: 30, dy: 0), for: 1.5) == [])
    }

    @Test(arguments: [CGVector(dx: 0, dy: 11), CGVector(dx: 0, dy: -11), CGVector(dx: -11, dy: 0)])
    func aShortSwipeCounts(offset: CGVector) {
        var trackpad = Trackpad()
        #expect(trackpad.drag(fingers(3), by: offset, for: 0.12).count == 1)
    }

    @Test func aPinchWithTheThumbIsNotASwipe() {
        var trackpad = Trackpad()
        let above = [1: CGPoint(x: 60, y: 80), 2: CGPoint(x: 75, y: 82), 3: CGPoint(x: 90, y: 80)] as [Int32: CGPoint]
        _ = trackpad.show(above.merging([4: CGPoint(x: 60, y: 30)]) { $1 }, for: 0.05)
        let pinched = above.mapValues { CGPoint(x: $0.x, y: $0.y - 22) }
        _ = trackpad.show(pinched.merging([4: CGPoint(x: 60, y: 40)]) { $1 }, for: 0.05)
        #expect(trackpad.lift() == [])
    }

    @Test func spreadingFingersIsNotASwipe() {
        var trackpad = Trackpad()
        _ = trackpad.show([1: CGPoint(x: 70, y: 50), 2: CGPoint(x: 75, y: 50), 3: CGPoint(x: 80, y: 50)], for: 0.05)
        _ = trackpad.show([1: CGPoint(x: 30, y: 50), 2: CGPoint(x: 75, y: 50), 3: CGPoint(x: 120, y: 50)], for: 0.05)
        #expect(trackpad.lift() == [])
    }
}

@Suite struct SideTapTests {
    private let rest = CGPoint(x: 75, y: 50)

    @Test(arguments: [(CGFloat(50), Side.left), (100, .right)]) func tellsTheSides(x: CGFloat, side: Side) {
        var trackpad = Trackpad()
        _ = trackpad.show([1: rest], for: 0.4)
        _ = trackpad.show([1: rest, 2: CGPoint(x: x, y: 50)], for: 0.1)
        let first = trackpad.show([1: rest])
        _ = trackpad.show([1: rest, 3: CGPoint(x: x, y: 50)], for: 0.1)
        let second = trackpad.show([1: rest])
        #expect(first == [.sideTap(side)])
        #expect(second == [.sideTap(side)])
        #expect(trackpad.lift() == [])
    }

    @Test func aTwoFingerTapIsNotASideTap() {
        var trackpad = Trackpad()
        _ = trackpad.show([1: rest], for: 0.03)
        _ = trackpad.show([1: rest, 2: CGPoint(x: 100, y: 50)], for: 0.1)
        #expect(trackpad.show([1: rest]) == [])
        #expect(trackpad.lift() == [])
    }

    @Test func aMovingFingerIsPointingNotResting() {
        var trackpad = Trackpad()
        _ = trackpad.show([1: rest], for: 0.3)
        _ = trackpad.show([1: CGPoint(x: 90, y: 50)], for: 0.1)
        _ = trackpad.show([1: CGPoint(x: 90, y: 50), 2: CGPoint(x: 110, y: 50)], for: 0.1)
        #expect(trackpad.show([1: CGPoint(x: 90, y: 50)]) == [])
    }
}
