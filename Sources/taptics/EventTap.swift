import ApplicationServices
import TapticsCore

/// The one place where keyboard and pointer events of the whole session pass through the app.
@MainActor
final class EventTap {
    /// Edits the event in place and returns false to keep it from every other app.
    typealias Handler = @MainActor (CGEventType, CGEvent) -> Bool

    private let handler: Handler
    private let onInterruption: @MainActor () -> Void
    private var port: CFMachPort?
    private var source: CFRunLoopSource?

    init(handler: @escaping Handler, onInterruption: @escaping @MainActor () -> Void) {
        self.handler = handler
        self.onInterruption = onInterruption
    }

    var isRunning: Bool { port != nil }

    /// Pointer movement is left out: nothing needs it, and it is by far the most frequent event.
    private static let types: [CGEventType] = [
        .keyDown, .keyUp, .flagsChanged, .scrollWheel,
        .leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged,
    ]

    /// Returns false when macOS refuses, which means the Accessibility permission is missing.
    func start() -> Bool {
        if isRunning { return true }
        let mask = Self.types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                // The source below is on the main run loop, so this always runs on the main thread.
                nonisolated(unsafe) let event = event
                let tap = Unmanaged<EventTap>.fromOpaque(context).takeUnretainedValue()
                let isKept = MainActor.assumeIsolated { tap.receive(type, event) }
                return isKept ? Unmanaged.passUnretained(event) : nil
            }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        self.port = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return true
    }

    func stop() {
        guard let port else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        CFMachPortInvalidate(port)
        self.port = nil
        source = nil
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            onInterruption()
            // Turning the tap back on after the permission was withdrawn can block all input.
            if AXIsProcessTrusted(), let port { CGEvent.tapEnable(tap: port, enable: true) } else { stop() }
            return true
        }
        if event.getIntegerValueField(.eventSourceUserData) == SyntheticInput.marker { return true }
        return handler(type, event)
    }
}

/// Events made by the app itself. The marker lets the event tap wave them through instead of handling them again.
enum SyntheticInput {
    static let marker: Int64 = 0x74617074

    static func press(_ keystroke: Keystroke) {
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: keystroke.key, keyDown: isDown) else { continue }
            // Without this the event would inherit whatever modifiers are held at that moment.
            event.flags = CGEventFlags(rawValue: EventFlags(keystroke.modifiers).rawValue)
            post(event)
        }
    }

    static func click(at point: CGPoint) {
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
            else { continue }
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            post(event)
        }
    }

    private static func post(_ event: CGEvent) {
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        event.post(tap: .cgSessionEventTap)
    }
}
