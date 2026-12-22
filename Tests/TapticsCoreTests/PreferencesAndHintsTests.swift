import Foundation
import Testing

@testable import TapticsCore

@Suite struct PreferencesTests {
    @Test func everythingSurvivesSavingAndLoading() throws {
        var preferences = Preferences.standard
        preferences.isPaused = true
        preferences.gestures = Gesture.groups.flatMap(\.gestures).map { GestureBinding($0, .press(Keystroke(Key.tab, .command))) }
        preferences.holdRules = [
            HoldRule(trigger: .rightCommand, hold: .chord([.control, .option]), aloneKey: Key.escape),
            HoldRule(trigger: .rightOption, hold: .arrowLayer), HoldRule(trigger: .leftShift, hold: .unchanged),
        ]
        preferences.remaps = [KeyRemap(from: 10, to: 50)]
        preferences.shiftDeleteErasesForward = true
        preferences.chordsReachPointer = true
        preferences.aloneLimit = 0.4
        let loaded = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(preferences))
        #expect(loaded == preferences)
    }

    @Test func missingFieldsFallBackToTheDefaults() throws {
        let loaded = try JSONDecoder().decode(Preferences.self, from: Data(#"{"isPaused":true,"gestures":[]}"#.utf8))
        #expect(loaded.isPaused)
        #expect(loaded.gestures.isEmpty)
        #expect(loaded.shortcuts.map(\.keystroke) == Preferences.standard.shortcuts.map(\.keystroke))
        #expect(loaded.aloneLimit == 0.25)
    }

    @Test func damagedDataIsAnErrorNotAReset() {
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(Preferences.self, from: Data(#"{"shortcuts":"none"}"#.utf8))
        }
    }

    @Test func defaultsLeaveTypingAlone() {
        let rules = Preferences.standard.keyboardRules
        #expect(rules.holdRules.isEmpty && rules.remaps.isEmpty && !rules.shiftDeleteErasesForward)
        #expect(rules.shortcuts.count == Preferences.standard.shortcuts.count)
        #expect(rules.shortcuts.keys.allSatisfy { $0.modifiers == [.control, .option, .command] })
    }

    @Test func firstOfTwoEqualBindingsWins() {
        let preferences = Preferences(
            shortcuts: [ShortcutBinding(Keystroke(3), .showHints), ShortcutBinding(Keystroke(3), .layout(.fill))],
            gestures: [GestureBinding(.tap(fingers: 3), .showHints), GestureBinding(.tap(fingers: 3), .layout(.fill))])
        #expect(preferences.keyboardRules.shortcuts == [Keystroke(3): .showHints])
        #expect(preferences.gestureActions == [.tap(fingers: 3): .showHints])
    }
}

@Suite struct HintTests {
    @Test(arguments: [0, 1, 26, 27, 400, 676, 900]) func labelsAreUniqueAndNoneStartsAnother(count: Int) {
        let labels = HintSession(count: count).labels
        #expect(labels.count == min(count, HintSession.limit))
        #expect(Set(labels).count == labels.count)
        #expect(Set(labels.map(\.count)).count <= 1)
    }

    @Test func typingALabelChoosesIt() {
        var session = HintSession(count: 100)
        let label = Array(session.labels[42])
        let first = session.type(label[0])
        let second = session.type(Character(label[1].uppercased()))
        #expect(first == .waiting)
        #expect(second == .chosen(42))
    }

    @Test func wrongLettersAreIgnoredAndTheLastOneCanBeErased() {
        var session = HintSession(count: 2)
        let wrong = session.type("9")
        #expect(wrong == .waiting)
        #expect(session.typed.isEmpty)
        var long = HintSession(count: 100)
        _ = long.type("f")
        long.eraseLast()
        long.eraseLast()
        #expect(long.typed.isEmpty)
    }

    @Test func nothingToChooseFrom() {
        var session = HintSession(count: 0)
        let step = session.type("f")
        #expect(step == .waiting)
    }
}

@Suite struct ModifierKeyTests {
    @Test func everyKeyHasItsOwnCodeAndSideBit() {
        #expect(Set(ModifierKey.allCases.map(\.keyCode)).count == 8)
        #expect(Set(ModifierKey.allCases.map(\.sideBit)).count == 8)
        #expect(ModifierKey.allCases.allSatisfy { ModifierKey(keyCode: $0.keyCode) == $0 && $0.otherSide.otherSide == $0 })
        #expect(ModifierKey(keyCode: 57) == nil)
    }

    @Test func symbolsFollowTheUsualOrder() {
        #expect(([.command, .shift, .option, .control] as Modifiers).symbols == "⌃⌥⇧⌘")
    }
}
