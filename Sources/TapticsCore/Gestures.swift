import CoreGraphics
import Foundation

public enum Corner: String, CaseIterable, Codable, Sendable { case topLeft, topRight, bottomLeft, bottomRight }
public enum Direction: String, CaseIterable, Codable, Sendable { case left, right, up, down }
public enum Side: String, CaseIterable, Codable, Sendable { case left, right }

public enum Gesture: Hashable, Codable, Sendable {
    case tap(fingers: Int)
    case cornerTap(Corner)
    case swipe(fingers: Int, Direction)
    /// One finger stays down while a second one taps beside it.
    case sideTap(Side)

    /// Two-finger taps and swipes are missing on purpose: macOS uses them for secondary click and scrolling.
    public static let groups: [(title: String, gestures: [Gesture])] = [
        ("One finger", Corner.allCases.map(Gesture.cornerTap)),
        ("Rest one finger", Side.allCases.map(Gesture.sideTap)),
        ("Three fingers", [.tap(fingers: 3)] + Direction.allCases.map { .swipe(fingers: 3, $0) }),
        ("Four fingers", [.tap(fingers: 4)] + Direction.allCases.map { .swipe(fingers: 4, $0) }),
        ("Five fingers", [.tap(fingers: 5)] + Direction.allCases.map { .swipe(fingers: 5, $0) }),
    ]

    public var title: String {
        switch self {
        case .tap(let fingers): "Tap, \(Self.count(fingers))"
        case .swipe(let fingers, let direction): "Swipe \(direction.rawValue), \(Self.count(fingers))"
        case .cornerTap(.topLeft): "Tap the top left corner"
        case .cornerTap(.topRight): "Tap the top right corner"
        case .cornerTap(.bottomLeft): "Tap the bottom left corner"
        case .cornerTap(.bottomRight): "Tap the bottom right corner"
        case .sideTap(.left): "Rest a finger, tap on its left"
        case .sideTap(.right): "Rest a finger, tap on its right"
        }
    }

    private static func count(_ fingers: Int) -> String {
        switch fingers {
        case 3: "three fingers"
        case 4: "four fingers"
        default: "five fingers"
        }
    }
}

public struct TouchFrame: Sendable {
    public struct Contact: Sendable {
        public var id: Int32
        /// 0 to 1 on both axes, with the origin at the corner nearest the user's left hand.
        public var position: CGPoint

        public init(id: Int32, position: CGPoint) {
            self.id = id
            self.position = position
        }
    }

    /// Only fingers that touch the surface.
    public var contacts: [Contact]
    public var time: TimeInterval

    public init(contacts: [Contact], time: TimeInterval) {
        self.contacts = contacts
        self.time = time
    }
}

/// Follows the fingers of one trackpad, from the first landing until the last lift, and names what they did.
public struct GestureRecognizer: Sendable {
    /// Distances are in millimetres, so a gesture takes the same movement on a small and a large trackpad.
    public struct Limits: Sendable {
        public var tapDuration: TimeInterval = 0.3
        public var tapDrift: CGFloat = 3
        public var swipeDuration: TimeInterval = 1
        /// Short enough for a vertical swipe, which people make in 11 to 24 mm because a trackpad is not very deep.
        public var swipeDistance: CGFloat = 10
        public var cornerSize: CGFloat = 15
        public var restDuration: TimeInterval = 0.25

        public init() {}
    }

    private struct Track: Sendable {
        let id: Int32
        let start: CGPoint
        var last: CGPoint
        let landed: TimeInterval
        var drift: CGFloat = 0
        var isDown = true
    }

    private let surface: CGSize
    private let limits: Limits
    private var tracks: [Track] = []
    private var mostFingers = 0
    private var hasFired = false

    /// - Parameter surface: The size of the trackpad in millimetres.
    public init(surface: CGSize, limits: Limits = Limits()) {
        self.surface = surface
        self.limits = limits
    }

    public mutating func feed(_ frame: TouchFrame) -> Gesture? {
        let lifted = update(with: frame)
        if frame.contacts.isEmpty {
            defer {
                tracks = []
                mostFingers = 0
                hasFired = false
            }
            return hasFired ? nil : finishedGesture(at: frame.time)
        }
        guard let side = sideTap(lifted: lifted, at: frame.time) else { return nil }
        hasFired = true
        return .sideTap(side)
    }

    private mutating func update(with frame: TouchFrame) -> [Track] {
        for contact in frame.contacts {
            let point = CGPoint(x: contact.position.x * surface.width, y: contact.position.y * surface.height)
            if let index = tracks.firstIndex(where: { $0.id == contact.id && $0.isDown }) {
                tracks[index].last = point
                tracks[index].drift = max(tracks[index].drift, distance(tracks[index].start, point))
            } else {
                tracks.append(Track(id: contact.id, start: point, last: point, landed: frame.time))
            }
        }
        mostFingers = max(mostFingers, frame.contacts.count)

        let touching = Set(frame.contacts.map(\.id))
        var lifted: [Track] = []
        for index in tracks.indices where tracks[index].isDown && !touching.contains(tracks[index].id) {
            tracks[index].isDown = false
            lifted.append(tracks[index])
        }
        return lifted
    }

    private func sideTap(lifted: [Track], at time: TimeInterval) -> Side? {
        let resting = tracks.filter(\.isDown)
        guard mostFingers == 2, lifted.count == 1, resting.count == 1 else { return nil }
        let tap = lifted[0], rest = resting[0]
        guard tap.landed - rest.landed >= limits.restDuration, isTap(tap, until: time), rest.drift <= limits.tapDrift
        else { return nil }
        return tap.start.x < rest.last.x ? .left : .right
    }

    private func isTap(_ track: Track, until time: TimeInterval) -> Bool {
        time - track.landed <= limits.tapDuration && track.drift <= limits.tapDrift
    }

    private func finishedGesture(at time: TimeInterval) -> Gesture? {
        // More landings than fingers means someone was drumming or resting a palm.
        guard let first = tracks.first, tracks.count == mostFingers else { return nil }
        if tracks.allSatisfy({ isTap($0, until: time) }), time - first.landed <= limits.tapDuration {
            if mostFingers == 1 { return corner(at: first.start).map(Gesture.cornerTap) }
            return (3...5).contains(mostFingers) ? .tap(fingers: mostFingers) : nil
        }
        guard (3...5).contains(mostFingers), time - first.landed <= limits.swipeDuration else { return nil }
        return swipeDirection().map { .swipe(fingers: mostFingers, $0) }
    }

    private func corner(at point: CGPoint) -> Corner? {
        let left = point.x <= limits.cornerSize, right = point.x >= surface.width - limits.cornerSize
        let bottom = point.y <= limits.cornerSize, top = point.y >= surface.height - limits.cornerSize
        return switch (left, right, top, bottom) {
        case (true, _, true, _): .topLeft
        case (_, true, true, _): .topRight
        case (true, _, _, true): .bottomLeft
        case (_, true, _, true): .bottomRight
        default: nil
        }
    }

    private func swipeDirection() -> Direction? {
        let count = CGFloat(tracks.count)
        let dx = tracks.map { $0.last.x - $0.start.x }.reduce(0, +) / count
        let dy = tracks.map { $0.last.y - $0.start.y }.reduce(0, +) / count
        guard max(abs(dx), abs(dy)) >= limits.swipeDistance else { return nil }
        // In a pinch the thumb moves against the other fingers, whose movement alone can make the average long enough.
        let length = hypot(dx, dy)
        guard tracks.allSatisfy({ (($0.last.x - $0.start.x) * dx + ($0.last.y - $0.start.y) * dy) / length > -limits.tapDrift })
        else { return nil }
        // A diagonal is ambiguous, and doing nothing is better than guessing an axis.
        if abs(dx) >= 2 * abs(dy) { return dx < 0 ? .left : .right }
        if abs(dy) >= 2 * abs(dx) { return dy < 0 ? .down : .up }
        return nil
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
}
