import Testing

@testable import TapticsCore

private let chord: Modifiers = [.control, .option, .command]
private let chordOnRightCommand = HoldRule(trigger: .rightCommand, hold: .chord(chord))
private let a: KeyCode = 0
private let b: KeyCode = 11

/// Produces the flags real hardware would report, so the engine sees held modifiers the way macOS sends them.
private struct Keyboard {
    var engine: KeyboardEngine
    var down: [ModifierKey] = []
    var time = 0.0

    init(_ rules: KeyboardRules) { engine = KeyboardEngine(rules: rules) }

    var flags: EventFlags {
        down.reduce(into: EventFlags(rawValue: 0)) { $0.rawValue |= $1.sideBit | $1.sharedBit }
    }

    mutating func press(_ key: ModifierKey, after delay: Double = 0.05) -> Verdict {
        down.append(key)
        return send(.modifierChange, key.keyCode, after: delay)
    }

    mutating func release(_ key: ModifierKey, after delay: Double = 0.05) -> Verdict {
        down.removeAll { $0 == key }
        return send(.modifierChange, key.keyCode, after: delay)
    }

    mutating func send(_ kind: InputEvent.Kind, _ key: KeyCode = 0, isRepeat: Bool = false, after delay: Double = 0.05) -> Verdict {
        time += delay
        return engine.handle(InputEvent(kind, key: key, flags: flags, isRepeat: isRepeat, time: time))
    }
}

/// The key and modifiers the front app would see, or nil when it sees nothing.
private func seen(_ verdict: Verdict, original: Keystroke) -> Keystroke? {
    switch verdict.delivery {
    case .untouched: original
    case .rewritten(let key, let flags): Keystroke(key, flags.modifiers)
    case .withheld: nil
    }
}

@Suite struct HoldKeyTests {
    @Test func noRulesLeaveEveryEventUntouched() {
        var keyboard = Keyboard(KeyboardRules())
        #expect(keyboard.press(.rightCommand) == Verdict(delivery: .untouched))
        #expect(keyboard.send(.keyDown, a) == Verdict(delivery: .untouched))
        #expect(keyboard.send(.pointer) == Verdict(delivery: .untouched))
        #expect(keyboard.release(.rightCommand) == Verdict(delivery: .untouched))
    }

    @Test func triggerIsHiddenAndItsChordIsAdded() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [chordOnRightCommand]))
        let pressed = keyboard.press(.rightCommand)
        let down = keyboard.send(.keyDown, a)
        let up = keyboard.send(.keyUp, a)
        let released = keyboard.release(.rightCommand)
        let after = keyboard.send(.keyDown, a)
        #expect(pressed == .withheld())
        #expect(seen(down, original: Keystroke(a)) == Keystroke(a, chord))
        #expect(seen(up, original: Keystroke(a)) == Keystroke(a, chord))
        #expect(released == .withheld())
        #expect(after == Verdict(delivery: .untouched))
    }

    @Test func triggersOwnModifierDoesNotLeakIntoAChordWithoutIt() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [HoldRule(trigger: .rightCommand, hold: .chord([.control, .shift]))]))
        _ = keyboard.press(.rightCommand)
        let down = keyboard.send(.keyDown, a)
        #expect(seen(down, original: Keystroke(a)) == Keystroke(a, [.control, .shift]))
    }

    @Test func sameModifierOnTheOtherSideKeepsWorking() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [HoldRule(trigger: .rightCommand, hold: .chord(.control))]))
        _ = keyboard.press(.leftCommand)
        _ = keyboard.press(.rightCommand)
        let both = keyboard.send(.keyDown, a)
        #expect(seen(both, original: Keystroke(a)) == Keystroke(a, [.command, .control]))
        // Command is still down on the left, so only the side bit reveals this release.
        #expect(keyboard.release(.rightCommand) == .withheld())
        let leftOnly = keyboard.send(.keyDown, a)
        #expect(seen(leftOnly, original: Keystroke(a, .command)) == Keystroke(a, .command))
    }

    @Test func modifiersPressedDuringAHoldDoNotCarryTheTrigger() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [chordOnRightCommand]))
        _ = keyboard.press(.rightCommand)
        let shift = keyboard.press(.leftShift)
        #expect(seen(shift, original: Keystroke(56)) == Keystroke(56, .shift))
        let down = keyboard.send(.keyDown, a)
        #expect(seen(down, original: Keystroke(a)) == Keystroke(a, chord.union(.shift)))
    }

    @Test(arguments: [false, true]) func pointerGetsTheChordOnlyWhenAsked(reaches: Bool) {
        var keyboard = Keyboard(KeyboardRules(holdRules: [chordOnRightCommand], chordsReachPointer: reaches))
        _ = keyboard.press(.rightCommand)
        let click = keyboard.send(.pointer)
        #expect(seen(click, original: Keystroke(0, .command)) == Keystroke(0, reaches ? chord : []))
    }

    @Test func releaseSeenWithoutItsPressPassesThrough() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [chordOnRightCommand]))
        #expect(keyboard.release(.rightCommand) == Verdict(delivery: .untouched))
    }

    @Test func forgettingHeldKeysEndsAStuckChord() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [chordOnRightCommand]))
        _ = keyboard.press(.rightCommand)
        keyboard.engine.forgetHeldKeys()
        keyboard.down = []
        #expect(keyboard.send(.keyDown, a) == Verdict(delivery: .untouched))
    }

    @Test func changingRulesDuringAHoldForgetsIt() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [chordOnRightCommand]))
        _ = keyboard.press(.rightCommand)
        keyboard.engine.rules = KeyboardRules()
        #expect(keyboard.send(.keyDown, a) == Verdict(delivery: .untouched))
    }
}

@Suite struct AloneKeyTests {
    private let rule = HoldRule(trigger: .rightCommand, hold: .chord(chord), aloneKey: Key.escape)

    @Test(arguments: [(0.1, true), (0.24, true), (0.4, false)]) func onlyAShortPressTypesTheKey(length: Double, types: Bool) {
        var keyboard = Keyboard(KeyboardRules(holdRules: [rule], aloneLimit: 0.25))
        _ = keyboard.press(.rightCommand)
        let released = keyboard.release(.rightCommand, after: length)
        #expect(released == .withheld(types ? .press(Key.escape) : nil))
    }

    @Test(arguments: [InputEvent.Kind.keyDown, .pointer]) func usingTheHoldCancelsTheKey(kind: InputEvent.Kind) {
        var keyboard = Keyboard(KeyboardRules(holdRules: [rule]))
        _ = keyboard.press(.rightCommand)
        _ = keyboard.send(kind, a, after: 0.01)
        #expect(keyboard.release(.rightCommand, after: 0.01) == .withheld())
    }

    @Test func anotherModifierCancelsTheKey() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [rule]))
        _ = keyboard.press(.rightCommand)
        _ = keyboard.press(.leftShift, after: 0.01)
        _ = keyboard.release(.leftShift, after: 0.01)
        #expect(keyboard.release(.rightCommand, after: 0.01) == .withheld())
    }

    @Test func unchangedTriggerStillActsAsItself() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [HoldRule(trigger: .leftShift, hold: .unchanged, aloneKey: Key.tab)]))
        #expect(keyboard.press(.leftShift) == Verdict(delivery: .untouched))
        #expect(keyboard.release(.leftShift) == Verdict(delivery: .untouched, effect: .press(Key.tab)))
        _ = keyboard.press(.leftShift)
        #expect(keyboard.send(.keyDown, a) == Verdict(delivery: .untouched))
        #expect(keyboard.release(.leftShift) == Verdict(delivery: .untouched))
    }
}

@Suite struct KeyRewritingTests {
    @Test func arrowLayerTurnsLettersIntoArrows() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [HoldRule(trigger: .rightOption, hold: .arrowLayer)]))
        _ = keyboard.press(.rightOption)
        for (letter, arrow) in [(Key.h, Key.left), (Key.j, Key.down), (Key.k, Key.up), (Key.l, Key.right)] {
            let down = keyboard.send(.keyDown, letter)
            #expect(seen(down, original: Keystroke(letter)) == Keystroke(arrow))
            let up = keyboard.send(.keyUp, letter)
            #expect(seen(up, original: Keystroke(letter)) == Keystroke(arrow))
        }
        let other = keyboard.send(.keyDown, a)
        #expect(seen(other, original: Keystroke(a, .option)) == Keystroke(a))
    }

    @Test func arrowIsReleasedEvenWhenTheLayerIsLetGoFirst() {
        var keyboard = Keyboard(KeyboardRules(holdRules: [HoldRule(trigger: .rightOption, hold: .arrowLayer)]))
        _ = keyboard.press(.rightOption)
        _ = keyboard.send(.keyDown, Key.h)
        _ = keyboard.release(.rightOption)
        let up = keyboard.send(.keyUp, Key.h)
        #expect(seen(up, original: Keystroke(Key.h)) == Keystroke(Key.left))
    }

    @Test func remapsSwapTwoKeysWithoutChaining() {
        var keyboard = Keyboard(KeyboardRules(remaps: [a: b, b: a]))
        let first = keyboard.send(.keyDown, a), second = keyboard.send(.keyDown, b)
        #expect(seen(first, original: Keystroke(a)) == Keystroke(b))
        #expect(seen(second, original: Keystroke(b)) == Keystroke(a))
    }

    @Test func shiftDeleteErasesForwardOnlyWithShiftAlone() {
        var keyboard = Keyboard(KeyboardRules(shiftDeleteErasesForward: true))
        let plain = keyboard.send(.keyDown, Key.delete)
        #expect(plain == Verdict(delivery: .untouched))
        _ = keyboard.press(.leftShift)
        let shifted = keyboard.send(.keyDown, Key.delete)
        #expect(seen(shifted, original: Keystroke(Key.delete)) == Keystroke(Key.forwardDelete))
        _ = keyboard.press(.leftCommand)
        let more = keyboard.send(.keyDown, Key.delete)
        #expect(more == Verdict(delivery: .untouched))
    }
}

@Suite struct ShortcutTests {
    private let rules = KeyboardRules(holdRules: [chordOnRightCommand], shortcuts: [Keystroke(Key.f, chord): .layout(.fill)])

    @Test func shortcutRunsOnceAndNeverReachesTheApp() {
        var keyboard = Keyboard(rules)
        _ = keyboard.press(.rightCommand)
        #expect(keyboard.send(.keyDown, Key.f) == .withheld(.run(.layout(.fill))))
        #expect(keyboard.send(.keyDown, Key.f, isRepeat: true) == .withheld())
        #expect(keyboard.send(.keyUp, Key.f) == .withheld())
    }

    @Test func releaseStaysHiddenWhenTheChordEndsFirst() {
        var keyboard = Keyboard(rules)
        _ = keyboard.press(.rightCommand)
        _ = keyboard.send(.keyDown, Key.f)
        _ = keyboard.release(.rightCommand)
        #expect(keyboard.send(.keyDown, Key.f, isRepeat: true) == .withheld())
        #expect(keyboard.send(.keyUp, Key.f) == .withheld())
    }

    @Test func extraModifierIsADifferentShortcut() {
        var keyboard = Keyboard(rules)
        _ = keyboard.press(.rightCommand)
        _ = keyboard.press(.leftShift)
        let down = keyboard.send(.keyDown, Key.f)
        #expect(down.effect == nil)
    }

    @Test func recordingLetsTheShortcutThroughWithItsChord() {
        var keyboard = Keyboard(rules)
        keyboard.engine.recording = .keystroke
        _ = keyboard.press(.rightCommand)
        let down = keyboard.send(.keyDown, Key.f)
        #expect(seen(down, original: Keystroke(Key.f)) == Keystroke(Key.f, chord))
    }

    @Test func recordingAKeyIgnoresExistingSwaps() {
        var keyboard = Keyboard(KeyboardRules(remaps: [a: b]))
        keyboard.engine.recording = .key
        #expect(keyboard.send(.keyDown, a) == Verdict(delivery: .untouched))
    }

    @Test func capturingTakesKeysButNotModifiersOrEarlierReleases() {
        var keyboard = Keyboard(KeyboardRules())
        _ = keyboard.send(.keyDown, b)
        keyboard.engine.isCapturing = true
        #expect(keyboard.send(.keyUp, b) == Verdict(delivery: .untouched))
        #expect(keyboard.press(.leftShift) == Verdict(delivery: .untouched))
        #expect(keyboard.send(.keyDown, a) == .withheld(.captured(a)))
        keyboard.engine.isCapturing = false
        #expect(keyboard.send(.keyUp, a) == .withheld())
        #expect(keyboard.send(.keyDown, a) == Verdict(delivery: .untouched))
    }
}
