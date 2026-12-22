import AppKit
import TapticsCore
import SwiftUI

@MainActor
@Observable
final class AppStatus {
    var canControl = AXIsProcessTrusted()
    var isWorking = false
    var hasTrackpadSupport = true
}

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = PreferencesStore()
    private let status = AppStatus()
    private let trackpad = TrackpadReader()
    private let accessibility = AccessibilityWorker()
    private var engine = KeyboardEngine()
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var permissionTimer: Timer?
    private var isSearchingForHints = false

    private lazy var hints = HintOverlay { [weak self] isVisible in self?.engine.isCapturing = isVisible }
    private lazy var tap = EventTap(
        handler: { [weak self] in self?.receive($0, $1) ?? true },
        onInterruption: { [weak self] in self?.engine.forgetHeldKeys() })

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        store.onChange = { [weak self] in self?.sync() }
        store.recorder.onChange = { [weak self] in self?.sync() }
        let notifications = NSWorkspace.shared.notificationCenter
        notifications.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        notifications.addObserver(
            self, selector: #selector(frontAppChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        // macOS does not announce a change of this permission.
        permissionTimer = .scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPermission() }
        }
        sync()
        if !status.canControl { showSettings() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    private func checkPermission() {
        let isTrusted = AXIsProcessTrusted()
        let shouldRetry = isTrusted && !store.preferences.isPaused && !tap.isRunning
        guard isTrusted != status.canControl || shouldRetry else { return }
        status.canControl = isTrusted
        sync()
    }

    private func sync() {
        let preferences = store.preferences
        engine.rules = preferences.keyboardRules
        engine.recording = store.recorder.mode

        let shouldRun = status.canControl && !preferences.isPaused
        if shouldRun {
            status.isWorking = tap.start()
        } else {
            tap.stop()
            hints.hide()
            engine.forgetHeldKeys()
            status.isWorking = false
        }

        status.hasTrackpadSupport = trackpad.isAvailable
        let actions = preferences.gestureActions
        if status.isWorking, !actions.isEmpty {
            trackpad.start { [weak self] gesture in
                guard let action = actions[gesture] else { return }
                Task { @MainActor in self?.run(action) }
            }
        } else {
            trackpad.stop()
        }

        let image = NSImage(
            systemSymbolName: status.isWorking ? "hand.tap" : "hand.raised.slash", accessibilityDescription: "Taptics")
        image?.isTemplate = true
        statusItem?.button?.image = image
    }

    @objc private func didWake() {
        engine.forgetHeldKeys()
        trackpad.restart()
    }

    @objc private func frontAppChanged() { hints.hide() }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let kind: InputEvent.Kind = switch type {
        case .keyDown: .keyDown
        case .keyUp: .keyUp
        case .flagsChanged: .modifierChange
        default: .pointer
        }
        if kind == .pointer, hints.isVisible { hints.hide() }
        let key = kind == .pointer ? 0 : KeyCode(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let verdict = engine.handle(
            InputEvent(
                kind, key: key, flags: EventFlags(rawValue: event.flags.rawValue),
                isRepeat: kind == .keyDown && event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
                time: ProcessInfo.processInfo.systemUptime))

        switch verdict.effect {
        case .press(let key): SyntheticInput.press(Keystroke(key))
        case .run(let action): run(action)
        case .captured(let key): hints.type(key, event.character)
        case nil: break
        }

        switch verdict.delivery {
        case .untouched: return true
        case .withheld: return false
        case .rewritten(let newKey, let flags):
            event.flags = CGEventFlags(rawValue: flags.rawValue)
            if newKey != key { event.setIntegerValueField(.keyboardEventKeycode, value: Int64(newKey)) }
            return true
        }
    }

    private func run(_ action: Action) {
        if case .press(let keystroke) = action { return SyntheticInput.press(keystroke) }
        guard let app = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
        let screens = NSScreen.usableFrames
        switch action {
        case .press: break
        case .layout(let layout): Task { await accessibility.apply(layout, app: app, screens: screens) }
        case .window(let command): Task { await accessibility.perform(command, app: app, screens: screens) }
        case .showHints: showHints(app: app)
        }
    }

    private func showHints(app: pid_t) {
        guard !isSearchingForHints else { return }
        isSearchingForHints = true
        let screens = NSScreen.screens.map(\.topLeftFrame)
        Task {
            let targets = await accessibility.clickableFrames(app: app, screens: screens)
            isSearchingForHints = false
            // The answer can arrive after the user has already moved on.
            if tap.isRunning, NSWorkspace.shared.frontmostApplication?.processIdentifier == app { hints.show(targets) }
        }
    }

    // MARK: Menu and settings window

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !status.canControl {
            menu.addItem(item("Finish setting up…", #selector(showSettings)))
            menu.addItem(.separator())
        }
        let pause = item("Pause", #selector(togglePause))
        pause.state = store.preferences.isPaused ? .on : .off
        menu.addItem(pause)
        menu.addItem(item("Settings…", #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Taptics", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func togglePause() { store.preferences.isPaused.toggle() }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: store, status: status)))
            window.title = "Taptics"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 620, height: 520))
            window.center()
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}

extension CGEvent {
    fileprivate var character: Character? {
        var length = 0
        var units = [UniChar](repeating: 0, count: 4)
        keyboardGetUnicodeString(maxStringLength: units.count, actualStringLength: &length, unicodeString: &units)
        return String(utf16CodeUnits: units, count: length).first
    }
}
