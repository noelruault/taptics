import AppKit
import Observation
import TapticsCore

/// Takes the next key press for one field of the settings window.
/// The state lives here and not in the button, because `@State` only builds with the full Xcode, and Homebrew users may lack it.
@MainActor
@Observable
final class KeyRecorder {
    private(set) var field: String?

    @ObservationIgnored private(set) var mode = KeyboardEngine.Recording.off
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var monitor: Any?

    func start(_ field: String, _ mode: KeyboardEngine.Recording, onRecord: @escaping (Keystroke) -> Void) {
        stop()
        self.field = field
        self.mode = mode
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.stop()
            onRecord(Keystroke(event.keyCode, EventFlags(rawValue: UInt64(event.modifierFlags.rawValue)).modifiers))
            return nil
        }
        onChange?()
    }

    func stop() {
        guard field != nil else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        field = nil
        mode = .off
        onChange?()
    }
}
