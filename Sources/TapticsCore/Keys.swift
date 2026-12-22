/// A hardware key position, as reported by macOS. It does not depend on the keyboard layout.
public typealias KeyCode = UInt16

public enum Key {
    public static let h: KeyCode = 4
    public static let j: KeyCode = 38
    public static let k: KeyCode = 40
    public static let l: KeyCode = 37
    public static let f: KeyCode = 3
    public static let z: KeyCode = 6
    public static let returnKey: KeyCode = 36
    public static let tab: KeyCode = 48
    public static let space: KeyCode = 49
    public static let delete: KeyCode = 51
    public static let escape: KeyCode = 53
    public static let forwardDelete: KeyCode = 117
    public static let left: KeyCode = 123
    public static let right: KeyCode = 124
    public static let down: KeyCode = 125
    public static let up: KeyCode = 126
}

/// Modifiers without a side, the way a shortcut is written down.
public struct Modifiers: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let control = Modifiers(rawValue: 1)
    public static let option = Modifiers(rawValue: 2)
    public static let shift = Modifiers(rawValue: 4)
    public static let command = Modifiers(rawValue: 8)

    public var symbols: String {
        ModifierKey.leftHand.filter { contains($0.modifier) }.map(\.symbol).joined()
    }
}

public struct Keystroke: Hashable, Codable, Sendable {
    public var key: KeyCode
    public var modifiers: Modifiers

    public init(_ key: KeyCode, _ modifiers: Modifiers = []) {
        self.key = key
        self.modifiers = modifiers
    }
}

/// One physical modifier key.
public enum ModifierKey: String, CaseIterable, Codable, Sendable {
    case leftControl, leftOption, leftShift, leftCommand
    case rightControl, rightOption, rightShift, rightCommand

    static let leftHand: [ModifierKey] = [.leftControl, .leftOption, .leftShift, .leftCommand]

    public init?(keyCode: KeyCode) {
        guard let match = Self.allCases.first(where: { $0.keyCode == keyCode }) else { return nil }
        self = match
    }

    public var keyCode: KeyCode {
        switch self {
        case .leftControl: 59
        case .leftOption: 58
        case .leftShift: 56
        case .leftCommand: 55
        case .rightControl: 62
        case .rightOption: 61
        case .rightShift: 60
        case .rightCommand: 54
        }
    }

    public var modifier: Modifiers {
        switch self {
        case .leftControl, .rightControl: .control
        case .leftOption, .rightOption: .option
        case .leftShift, .rightShift: .shift
        case .leftCommand, .rightCommand: .command
        }
    }

    public var symbol: String {
        switch self {
        case .leftControl, .rightControl: "⌃"
        case .leftOption, .rightOption: "⌥"
        case .leftShift, .rightShift: "⇧"
        case .leftCommand, .rightCommand: "⌘"
        }
    }

    public var title: String {
        switch self {
        case .leftControl: "Left Control"
        case .leftOption: "Left Option"
        case .leftShift: "Left Shift"
        case .leftCommand: "Left Command"
        case .rightControl: "Right Control"
        case .rightOption: "Right Option"
        case .rightShift: "Right Shift"
        case .rightCommand: "Right Command"
        }
    }

    var otherSide: ModifierKey {
        switch self {
        case .leftControl: .rightControl
        case .leftOption: .rightOption
        case .leftShift: .rightShift
        case .leftCommand: .rightCommand
        case .rightControl: .leftControl
        case .rightOption: .leftOption
        case .rightShift: .leftShift
        case .rightCommand: .leftCommand
        }
    }

    /// The bit that tells this key apart from its twin on the other side (NX_DEVICE…KEYMASK in IOLLEvent.h).
    var sideBit: UInt64 {
        switch self {
        case .leftControl: 0x0001
        case .leftShift: 0x0002
        case .rightShift: 0x0004
        case .leftCommand: 0x0008
        case .rightCommand: 0x0010
        case .leftOption: 0x0020
        case .rightOption: 0x0040
        case .rightControl: 0x2000
        }
    }

    /// The bit shared by both sides (CGEventFlags).
    var sharedBit: UInt64 {
        switch modifier {
        case .shift: 0x2_0000
        case .control: 0x4_0000
        case .option: 0x8_0000
        default: 0x10_0000
        }
    }
}

/// The raw flags word of a keyboard or pointer event.
public struct EventFlags: Hashable, Sendable {
    public var rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }

    public init(_ modifiers: Modifiers) {
        rawValue = 0
        insert(modifiers)
    }

    /// Real arrow and forward delete events carry these, and some apps check for them.
    static let functionKey: UInt64 = 0x80_0000
    static let arrowKey: UInt64 = 0xA0_0000

    public var modifiers: Modifiers {
        ModifierKey.leftHand.reduce(into: Modifiers()) { result, key in
            if rawValue & key.sharedBit != 0 { result.insert(key.modifier) }
        }
    }

    public mutating func insert(_ modifiers: Modifiers) {
        for key in ModifierKey.leftHand where modifiers.contains(key.modifier) {
            // An existing side bit already says which hand is holding it.
            if rawValue & key.sharedBit == 0 { rawValue |= key.sideBit }
            rawValue |= key.sharedBit
        }
    }

    public mutating func remove(_ modifiers: Modifiers) {
        for key in ModifierKey.allCases where modifiers.contains(key.modifier) {
            rawValue &= ~(key.sharedBit | key.sideBit)
        }
    }

    public func contains(_ key: ModifierKey) -> Bool { rawValue & key.sideBit != 0 }

    public mutating func remove(_ key: ModifierKey) {
        rawValue &= ~key.sideBit
        if !contains(key.otherSide) { rawValue &= ~key.sharedBit }
    }
}
