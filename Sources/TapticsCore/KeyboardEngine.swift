import Foundation

/// What a modifier key does while it is held, and what it types when pressed and released on its own.
public struct HoldRule: Hashable, Codable, Identifiable, Sendable {
    public enum Hold: Hashable, Codable, Sendable {
        case unchanged
        case chord(Modifiers)
        case arrowLayer
    }

    public var trigger: ModifierKey
    public var hold: Hold
    public var aloneKey: KeyCode?

    public var id: ModifierKey { trigger }

    public init(trigger: ModifierKey, hold: Hold, aloneKey: KeyCode? = nil) {
        self.trigger = trigger
        self.hold = hold
        self.aloneKey = aloneKey
    }

    var replacesTrigger: Bool { hold != .unchanged }
}

public struct KeyboardRules: Equatable, Sendable {
    public var holdRules: [ModifierKey: HoldRule]
    public var remaps: [KeyCode: KeyCode]
    public var shortcuts: [Keystroke: Action]
    public var shiftDeleteErasesForward: Bool
    public var chordsReachPointer: Bool
    /// Longest press, in seconds, that still counts as pressing a hold key on its own.
    public var aloneLimit: TimeInterval

    public init(
        holdRules: [HoldRule] = [], remaps: [KeyCode: KeyCode] = [:], shortcuts: [Keystroke: Action] = [:],
        shiftDeleteErasesForward: Bool = false, chordsReachPointer: Bool = false, aloneLimit: TimeInterval = 0.25
    ) {
        self.holdRules = Dictionary(holdRules.map { ($0.trigger, $0) }, uniquingKeysWith: { first, _ in first })
        self.remaps = remaps
        self.shortcuts = shortcuts
        self.shiftDeleteErasesForward = shiftDeleteErasesForward
        self.chordsReachPointer = chordsReachPointer
        self.aloneLimit = aloneLimit
    }
}

public struct InputEvent: Sendable {
    public enum Kind: Sendable { case keyDown, keyUp, modifierChange, pointer }

    public var kind: Kind
    public var key: KeyCode
    public var flags: EventFlags
    public var isRepeat: Bool
    public var time: TimeInterval

    public init(_ kind: Kind, key: KeyCode = 0, flags: EventFlags = EventFlags([]), isRepeat: Bool = false, time: TimeInterval) {
        self.kind = kind
        self.key = key
        self.flags = flags
        self.isRepeat = isRepeat
        self.time = time
    }
}

public struct Verdict: Equatable, Sendable {
    public enum Delivery: Equatable, Sendable {
        case untouched
        case rewritten(key: KeyCode, flags: EventFlags)
        case withheld
    }

    public enum Effect: Equatable, Sendable {
        case press(KeyCode)
        case run(Action)
        /// A key typed while the engine is capturing, for the click hints.
        case captured(KeyCode)
    }

    public var delivery: Delivery
    public var effect: Effect?

    static func withheld(_ effect: Effect? = nil) -> Verdict { Verdict(delivery: .withheld, effect: effect) }
}

/// Decides what happens to every keyboard and pointer event. It holds no system objects, so tests can drive all of it.
public struct KeyboardEngine: Sendable {
    public var rules: KeyboardRules {
        didSet { if rules != oldValue { forgetHeldKeys() } }
    }
    /// Key presses are withheld and reported instead of reaching the front app.
    public var isCapturing = false
    public var recording = Recording.off

    public enum Recording: Sendable {
        case off
        /// Shortcuts stay quiet, so one that is already in use can be typed again.
        case keystroke
        /// Keys arrive as printed on the keyboard, so one that is already swapped can be chosen again.
        case key
    }

    private struct Press: Sendable {
        var since: TimeInterval
        var isAlone = true
    }

    private var held: [ModifierKey: Press] = [:]
    private var sentAs: [KeyCode: KeyCode] = [:]
    private var withheldKeys: Set<KeyCode> = []

    public init(rules: KeyboardRules = KeyboardRules()) { self.rules = rules }

    /// Call after events may have been missed, otherwise a release that was never seen leaves a chord stuck on.
    public mutating func forgetHeldKeys() {
        held = [:]
        sentAs = [:]
        withheldKeys = []
    }

    public mutating func handle(_ event: InputEvent) -> Verdict {
        switch event.kind {
        case .modifierChange: modifierChanged(event)
        case .keyDown: keyDown(event)
        case .keyUp: keyUp(event)
        case .pointer: pointer(event)
        }
    }

    private mutating func modifierChanged(_ event: InputEvent) -> Verdict {
        guard let key = ModifierKey(keyCode: event.key), let rule = rules.holdRules[key] else {
            markHeldKeysAsUsed()
            return deliver(event, flags: withoutTriggers(event.flags))
        }
        var effect: Verdict.Effect?
        if event.flags.contains(key) {
            markHeldKeysAsUsed()
            held[key] = Press(since: event.time)
        } else {
            guard let press = held.removeValue(forKey: key) else {
                return deliver(event, flags: withoutTriggers(event.flags))
            }
            if press.isAlone, event.time - press.since <= rules.aloneLimit, let aloneKey = rule.aloneKey {
                effect = .press(aloneKey)
            }
        }
        if rule.replacesTrigger { return .withheld(effect) }
        var verdict = deliver(event, flags: withoutTriggers(event.flags))
        verdict.effect = effect
        return verdict
    }

    private mutating func keyDown(_ event: InputEvent) -> Verdict {
        markHeldKeysAsUsed()
        if isCapturing {
            withheldKeys.insert(event.key)
            return .withheld(event.isRepeat ? nil : .captured(event.key))
        }
        if recording == .key { return Verdict(delivery: .untouched) }
        if event.isRepeat, withheldKeys.contains(event.key) { return .withheld() }

        var flags = withChords(withoutTriggers(event.flags))
        var key = rules.remaps[event.key] ?? event.key
        if holdsArrowLayer, let arrow = Self.arrows[key] {
            key = arrow
            flags.rawValue |= EventFlags.arrowKey
        }
        if rules.shiftDeleteErasesForward, key == Key.delete, flags.modifiers == .shift {
            key = Key.forwardDelete
            flags.remove(.shift)
            flags.rawValue |= EventFlags.functionKey
        }
        if recording == .off, let action = rules.shortcuts[Keystroke(key, flags.modifiers)] {
            withheldKeys.insert(event.key)
            return .withheld(event.isRepeat ? nil : .run(action))
        }
        sentAs[event.key] = key
        return deliver(event, key: key, flags: flags)
    }

    private mutating func keyUp(_ event: InputEvent) -> Verdict {
        if withheldKeys.remove(event.key) != nil { return .withheld() }
        // The release has to name the key that went down, even if the layer was let go first.
        let key = sentAs.removeValue(forKey: event.key) ?? event.key
        return deliver(event, key: key, flags: withChords(withoutTriggers(event.flags)))
    }

    private mutating func pointer(_ event: InputEvent) -> Verdict {
        markHeldKeysAsUsed()
        let flags = withoutTriggers(event.flags)
        return deliver(event, flags: rules.chordsReachPointer ? withChords(flags) : flags)
    }

    private func deliver(_ event: InputEvent, key: KeyCode? = nil, flags: EventFlags) -> Verdict {
        let key = key ?? event.key
        if key == event.key, flags == event.flags { return Verdict(delivery: .untouched) }
        return Verdict(delivery: .rewritten(key: key, flags: flags))
    }

    private mutating func markHeldKeysAsUsed() {
        for key in held.keys { held[key]?.isAlone = false }
    }

    private var heldRules: [HoldRule] { held.keys.compactMap { rules.holdRules[$0] } }

    private var holdsArrowLayer: Bool { heldRules.contains { $0.hold == .arrowLayer } }

    /// The hardware keeps reporting a withheld trigger as held, so Right Command would still turn K into ⌘K.
    private func withoutTriggers(_ flags: EventFlags) -> EventFlags {
        heldRules.filter(\.replacesTrigger).reduce(into: flags) { $0.remove($1.trigger) }
    }

    private func withChords(_ flags: EventFlags) -> EventFlags {
        heldRules.reduce(into: flags) { result, rule in
            if case .chord(let modifiers) = rule.hold { result.insert(modifiers) }
        }
    }

    private static let arrows: [KeyCode: KeyCode] = [
        Key.h: Key.left, Key.j: Key.down, Key.k: Key.up, Key.l: Key.right,
    ]
}
