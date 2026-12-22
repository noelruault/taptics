import Foundation

public enum WindowCommand: String, CaseIterable, Codable, Sendable {
    case putBack, nextScreen, previousScreen, tileApp, stackApp

    public var title: String {
        switch self {
        case .putBack: "Put the window back"
        case .nextScreen: "Send to the next screen"
        case .previousScreen: "Send to the previous screen"
        case .tileApp: "Tile this app's windows"
        case .stackApp: "Stack this app's windows"
        }
    }
}

/// Anything a shortcut or a gesture can do.
public enum Action: Hashable, Codable, Sendable {
    case layout(Layout)
    case window(WindowCommand)
    case showHints
    case press(Keystroke)
}

public struct ShortcutBinding: Hashable, Codable, Identifiable, Sendable {
    public var id: UUID
    public var keystroke: Keystroke
    public var action: Action

    public init(id: UUID = UUID(), _ keystroke: Keystroke, _ action: Action) {
        self.id = id
        self.keystroke = keystroke
        self.action = action
    }
}

public struct GestureBinding: Hashable, Codable, Identifiable, Sendable {
    public var id: UUID
    public var gesture: Gesture
    public var action: Action

    public init(id: UUID = UUID(), _ gesture: Gesture, _ action: Action) {
        self.id = id
        self.gesture = gesture
        self.action = action
    }
}

public struct KeyRemap: Hashable, Codable, Identifiable, Sendable {
    public var id: UUID
    public var from: KeyCode
    public var to: KeyCode

    public init(id: UUID = UUID(), from: KeyCode, to: KeyCode) {
        self.id = id
        self.from = from
        self.to = to
    }
}

public struct Preferences: Codable, Equatable, Sendable {
    public var isPaused = false
    public var shortcuts: [ShortcutBinding]
    public var gestures: [GestureBinding]
    public var holdRules: [HoldRule] = []
    public var remaps: [KeyRemap] = []
    public var shiftDeleteErasesForward = false
    public var chordsReachPointer = false
    public var aloneLimit: TimeInterval = 0.25

    public init(shortcuts: [ShortcutBinding] = [], gestures: [GestureBinding] = []) {
        self.shortcuts = shortcuts
        self.gestures = gestures
    }

    /// Ready to use, yet nothing about ordinary typing changes until the user asks for it.
    public static var standard: Preferences {
        let chord: Modifiers = [.control, .option, .command]
        return Preferences(
            shortcuts: [
                ShortcutBinding(Keystroke(Key.left, chord), .layout(.halfLeft)),
                ShortcutBinding(Keystroke(Key.right, chord), .layout(.halfRight)),
                ShortcutBinding(Keystroke(Key.up, chord), .layout(.halfTop)),
                ShortcutBinding(Keystroke(Key.down, chord), .layout(.halfBottom)),
                ShortcutBinding(Keystroke(Key.f, chord), .layout(.fill)),
                ShortcutBinding(Keystroke(Key.z, chord), .window(.putBack)),
                ShortcutBinding(Keystroke(Key.space, chord), .showHints),
            ],
            gestures: [GestureBinding(.tap(fingers: 4), .layout(.fill))])
    }

    public var keyboardRules: KeyboardRules {
        KeyboardRules(
            holdRules: holdRules,
            remaps: Dictionary(remaps.map { ($0.from, $0.to) }, uniquingKeysWith: { first, _ in first }),
            shortcuts: Dictionary(shortcuts.map { ($0.keystroke, $0.action) }, uniquingKeysWith: { first, _ in first }),
            shiftDeleteErasesForward: shiftDeleteErasesForward,
            chordsReachPointer: chordsReachPointer,
            aloneLimit: aloneLimit)
    }

    public var gestureActions: [Gesture: Action] {
        Dictionary(gestures.map { ($0.gesture, $0.action) }, uniquingKeysWith: { first, _ in first })
    }

    /// Settings saved by an older version lack the newer fields, and they still have to load.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let standard = Self.standard
        isPaused = try values.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false
        shortcuts = try values.decodeIfPresent([ShortcutBinding].self, forKey: .shortcuts) ?? standard.shortcuts
        gestures = try values.decodeIfPresent([GestureBinding].self, forKey: .gestures) ?? standard.gestures
        holdRules = try values.decodeIfPresent([HoldRule].self, forKey: .holdRules) ?? []
        remaps = try values.decodeIfPresent([KeyRemap].self, forKey: .remaps) ?? []
        shiftDeleteErasesForward = try values.decodeIfPresent(Bool.self, forKey: .shiftDeleteErasesForward) ?? false
        chordsReachPointer = try values.decodeIfPresent(Bool.self, forKey: .chordsReachPointer) ?? false
        aloneLimit = try values.decodeIfPresent(TimeInterval.self, forKey: .aloneLimit) ?? 0.25
    }
}
