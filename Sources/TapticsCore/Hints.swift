/// The labels shown over clickable things, and the letters typed so far.
public struct HintSession: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case waiting
        case chosen(Int)
    }

    /// Keys near the resting position come first, so short lists stay under the fingers.
    static let letters = Array("fjdkslaghrueiwoqptyvbnmcxz")
    public static let limit = letters.count * letters.count

    public let labels: [String]
    public private(set) var typed = ""

    public init(count: Int) { labels = Self.labels(for: count) }

    public mutating func type(_ character: Character) -> Step {
        let next = typed + character.lowercased()
        // A wrong letter is ignored rather than ending the session, so a typo costs one key and not the whole attempt.
        guard labels.contains(where: { $0.hasPrefix(next) }) else { return .waiting }
        typed = next
        return labels.firstIndex(of: next).map(Step.chosen) ?? .waiting
    }

    public mutating func eraseLast() { _ = typed.popLast() }

    /// Every label has the same length, so none is the start of another and the last letter always decides.
    static func labels(for count: Int) -> [String] {
        let count = min(max(count, 0), limit)
        if count <= letters.count { return letters.prefix(count).map(String.init) }
        return letters.flatMap { first in letters.map { String([first, $0]) } }.prefix(count).map { $0 }
    }
}
