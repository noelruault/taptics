import AppKit
import TapticsCore
import SwiftUI

struct SettingsView: View {
    @Bindable var store: PreferencesStore
    let status: AppStatus

    var body: some View {
        VStack(spacing: 0) {
            if !status.canControl { PermissionBanner() }
            TabView {
                ShortcutsPane(store: store).tabItem { Text("Shortcuts") }
                TrackpadPane(store: store, status: status).tabItem { Text("Trackpad") }
                KeysPane(store: store).tabItem { Text("Keys") }
            }
            .padding()
        }
        .frame(minWidth: 560, minHeight: 420)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in store.recorder.stop() }
    }
}

private struct PermissionBanner: View {
    private let accessibilityList = URL(
        string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!

    // macOS 27.3 renamed the list and no longer lets an app add itself to it.
    private var steps: LocalizedStringKey {
        if #available(macOS 27.3, *) {
            """
            1. Open the list, press **+** and choose Taptics.
            2. Choose **Override System Protections**, not Choose Apps.
            3. Press **OK** on each item, then **Allow**.
            """
        } else {
            "Open the list and switch Taptics on."
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: "lock").accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Taptics is waiting for permission").font(.headline)
                Text("It needs it to read key presses and to move windows, and starts by itself once you allow it.")
                Text(steps)
                Text("Already allowed? That entry belongs to an older copy: remove it with the minus button and add Taptics again.")
                    .font(.callout)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
            VStack(alignment: .trailing) {
                Button("Open the list") {
                    // macOS shows its own question once at most, and not at all since 27.3, so the page is opened here as well.
                    // The request still matters: it makes macOS offer Taptics by name in the list.
                    // The constant behind the option's name is a global variable, which Swift 6 does not allow reading.
                    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                    NSWorkspace.shared.open(accessibilityList)
                }
                Button("Show Taptics in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
            }
        }
        .padding()
        .background(.yellow.opacity(0.2))
    }
}

private struct ShortcutsPane: View {
    @Bindable var store: PreferencesStore

    var body: some View {
        Form {
            Section {
                ForEach($store.preferences.shortcuts) { $shortcut in
                    HStack {
                        KeystrokeField(keystroke: $shortcut.keystroke, id: "\(shortcut.id)", recorder: store.recorder)
                        ActionPicker(action: $shortcut.action, id: "\(shortcut.id) action", recorder: store.recorder)
                        Spacer()
                        RemoveButton { store.preferences.shortcuts.removeAll { $0.id == shortcut.id } }
                    }
                }
                Button("Add a shortcut") {
                    store.preferences.shortcuts.append(ShortcutBinding(Keystroke(Key.f, [.control, .option, .shift]), .layout(.fill)))
                }
            } footer: {
                Text("Click a shortcut to type a new one. If two rows use the same keys, the upper row wins.")
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
    }
}

private struct TrackpadPane: View {
    @Bindable var store: PreferencesStore
    let status: AppStatus
    @State private var systemSwipes = SystemSwipes.current()

    private let trackpadSettings = URL(string: "x-apple.systempreferences:com.apple.Trackpad-Settings.extension")!

    var body: some View {
        Form {
            Section {
                ForEach($store.preferences.gestures) { $binding in
                    VStack(alignment: .leading) {
                        HStack {
                            Picker("Gesture", selection: $binding.gesture) {
                                ForEach(Gesture.groups, id: \.title) { group in
                                    Section(group.title) {
                                        ForEach(group.gestures, id: \.self) { Text($0.title).tag($0) }
                                    }
                                }
                            }
                            .labelsHidden()
                            ActionPicker(action: $binding.action, id: "\(binding.id) action", recorder: store.recorder)
                            Spacer()
                            RemoveButton { store.preferences.gestures.removeAll { $0.id == binding.id } }
                        }
                        if systemSwipes.contains(binding.gesture) {
                            HStack {
                                Label("macOS also uses this swipe, so both happen.", systemImage: "exclamationmark.triangle")
                                    .foregroundStyle(.secondary)
                                Button("Trackpad settings") { NSWorkspace.shared.open(trackpadSettings) }
                                    .buttonStyle(.link)
                            }
                            .font(.callout)
                        }
                    }
                }
                Button("Add a gesture") {
                    store.preferences.gestures.append(GestureBinding(.tap(fingers: 3), .layout(.centred)))
                }
            } footer: {
                if !status.hasTrackpadSupport {
                    Text("This version of macOS does not offer what Taptics needs to read the trackpad, so gestures are off.")
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            systemSwipes = .current()
        }
    }
}

extension SystemSwipes {
    fileprivate static func current() -> SystemSwipes {
        func reader(_ domain: String) -> (String) -> Int? {
            // Without this the app keeps the values it read first, and the note stays after the user turned the swipe off.
            CFPreferencesAppSynchronize(domain as CFString)
            return { (CFPreferencesCopyAppValue($0 as CFString, domain as CFString) as? NSNumber)?.intValue }
        }
        return SystemSwipes(trackpad: reader("com.apple.AppleMultitouchTrackpad"), dock: reader("com.apple.dock"))
    }
}

private struct KeysPane: View {
    @Bindable var store: PreferencesStore

    private var unusedTriggers: [ModifierKey] {
        ModifierKey.allCases.filter { key in !store.preferences.holdRules.contains { $0.trigger == key } }
    }

    var body: some View {
        Form {
            Section {
                ForEach($store.preferences.holdRules) { $rule in
                    HoldRuleRow(rule: $rule, recorder: store.recorder) {
                        store.preferences.holdRules.removeAll { $0.trigger == rule.trigger }
                    }
                }
                Menu("Add a hold key") {
                    ForEach(unusedTriggers, id: \.self) { key in
                        Button(key.title) {
                            store.preferences.holdRules.append(
                                HoldRule(trigger: key, hold: .chord([.control, .option, .command])))
                        }
                    }
                }
                .fixedSize()
                if !store.preferences.holdRules.isEmpty {
                    Toggle("Chords also apply to clicks and scrolling", isOn: $store.preferences.chordsReachPointer)
                    LabeledContent("Longest press that counts as alone") {
                        HStack {
                            Slider(value: $store.preferences.aloneLimit, in: 0.1...0.6)
                                .accessibilityLabel("Longest press that counts as alone")
                            Text(
                                Measurement(value: (store.preferences.aloneLimit * 1000).rounded(), unit: UnitDuration.milliseconds),
                                format: .measurement(width: .abbreviated, usage: .asProvided))
                                .monospacedDigit()
                        }
                    }
                }
            } header: {
                Text("Hold keys")
            } footer: {
                Text("A hold key turns one modifier into a hyper key, which presses several modifiers at once, or into an arrow layer. It can also type a key when you press it on its own.")
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section("Swapped keys") {
                ForEach($store.preferences.remaps) { $remap in
                    HStack {
                        KeyField(key: $remap.from, id: "\(remap.id) from", recorder: store.recorder)
                        Text("types")
                        KeyField(key: $remap.to, id: "\(remap.id) to", recorder: store.recorder)
                        Spacer()
                        RemoveButton { store.preferences.remaps.removeAll { $0.id == remap.id } }
                    }
                }
                Button("Add a key") {
                    store.preferences.remaps.append(KeyRemap(from: Key.forwardDelete, to: Key.forwardDelete))
                }
                Toggle("Shift and Delete erases forward", isOn: $store.preferences.shiftDeleteErasesForward)
            }
        }
        .formStyle(.grouped)
    }
}

private struct HoldRuleRow: View {
    @Binding var rule: HoldRule
    let recorder: KeyRecorder
    let onRemove: () -> Void

    private enum Kind { case unchanged, chord, arrows }

    private var kind: Binding<Kind> {
        Binding {
            switch rule.hold {
            case .unchanged: .unchanged
            case .chord: .chord
            case .arrowLayer: .arrows
            }
        } set: { kind in
            rule.hold = switch kind {
            case .unchanged: .unchanged
            case .chord: .chord([.control, .option, .command])
            case .arrows: .arrowLayer
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(rule.trigger.title).font(.headline)
                Spacer()
                RemoveButton(action: onRemove)
            }
            Picker("While held", selection: kind) {
                Text("Presses several modifiers").tag(Kind.chord)
                Text("Turns H J K L into arrows").tag(Kind.arrows)
                Text("Works as usual").tag(Kind.unchanged)
            }
            if case .chord(let modifiers) = rule.hold {
                HStack {
                    ForEach([(Modifiers.control, "Control"), (.option, "Option"), (.shift, "Shift"), (.command, "Command")], id: \.1) {
                        modifier, name in
                        Toggle(name, isOn: Binding {
                            modifiers.contains(modifier)
                        } set: { isOn in
                            rule.hold = .chord(isOn ? modifiers.union(modifier) : modifiers.subtracting(modifier))
                        })
                    }
                }
                .toggleStyle(.checkbox)
            }
            HStack {
                Toggle("Types a key when pressed alone", isOn: Binding {
                    rule.aloneKey != nil
                } set: {
                    rule.aloneKey = $0 ? Key.escape : nil
                })
                .toggleStyle(.checkbox)
                if let aloneKey = rule.aloneKey {
                    KeyField(key: Binding { aloneKey } set: { rule.aloneKey = $0 }, id: "\(rule.trigger) alone", recorder: recorder)
                }
            }
        }
    }
}

private struct ActionPicker: View {
    @Binding var action: Action
    let id: String
    let recorder: KeyRecorder

    /// All keystrokes share one menu entry, and the field beside it says which one.
    private var choice: Binding<Action> {
        Binding {
            if case .press = action { .press(Keystroke(Key.space)) } else { action }
        } set: { action = $0 }
    }

    var body: some View {
        Picker("Action", selection: choice) {
            ForEach(Layout.groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.layouts, id: \.self) { Text($0.title).tag(Action.layout($0)) }
                }
            }
            Section("Windows") {
                ForEach(WindowCommand.allCases, id: \.self) { Text($0.title).tag(Action.window($0)) }
            }
            Section("Keyboard") {
                Text("Label everything clickable").tag(Action.showHints)
                Text("Press keys").tag(Action.press(Keystroke(Key.space)))
            }
        }
        .labelsHidden()
        if case .press(let keystroke) = action {
            KeystrokeField(keystroke: Binding { keystroke } set: { action = .press($0) }, id: id, recorder: recorder)
        }
    }
}

private struct RemoveButton: View {
    let action: () -> Void

    var body: some View {
        Button("Remove", systemImage: "minus.circle", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
    }
}

private struct KeyField: View {
    @Binding var key: KeyCode
    let id: String
    let recorder: KeyRecorder

    var body: some View {
        RecorderButton(label: KeyLabels.label(for: key), id: id, mode: .key, recorder: recorder) { key = $0.key }
    }
}

private struct KeystrokeField: View {
    @Binding var keystroke: Keystroke
    let id: String
    let recorder: KeyRecorder

    var body: some View {
        RecorderButton(label: keystroke.label, id: id, mode: .keystroke, recorder: recorder) { keystroke = $0 }
    }
}

/// A button that takes the next key press as its value. Clicking it again gives up.
private struct RecorderButton: View {
    let label: String
    let id: String
    let mode: KeyboardEngine.Recording
    let recorder: KeyRecorder
    let onRecord: (Keystroke) -> Void

    private var isActive: Bool { recorder.field == id }

    var body: some View {
        Button {
            if isActive { recorder.stop() } else { recorder.start(id, mode, onRecord: onRecord) }
        } label: {
            Text(isActive ? "Type it now" : label).frame(minWidth: 80)
        }
        .onDisappear { if isActive { recorder.stop() } }
    }
}
