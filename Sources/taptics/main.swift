import AppKit
import TapticsCore

let arguments = CommandLine.arguments.dropFirst()

switch arguments.first {
case "--version":
    print(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development build")
case "--check":
    let seconds = arguments.dropFirst().first.flatMap(Double.init) ?? 0
    SelfCheck.run(listeningFor: min(max(seconds, 0), 60))
case "--help", "-h":
    print(
        """
        taptics             open the app
        taptics --check     list the trackpads the app can read
        taptics --check 5   also count trackpad readings for 5 seconds
        taptics --version   show the version
        """)
default:
    let app = NSApplication.shared
    let controller = AppController()
    app.delegate = controller
    app.setActivationPolicy(.accessory)
    app.run()
}

/// Shows whether the trackpad can be read on this Mac. It only listens and never starts the event tap.
@MainActor
enum SelfCheck {
    static func run(listeningFor seconds: Double) {
        let trackpad = TrackpadReader()
        guard trackpad.isAvailable else { return print("Trackpad support: missing in this version of macOS") }
        trackpad.start { gesture in print("Gesture: \(gesture.title)") }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
        let report = trackpad.report()
        trackpad.stop()
        print("Trackpads: \(report.surfaces.count)")
        for surface in report.surfaces { print("  \(surface.width) x \(surface.height) mm") }
        if seconds > 0 { print("Readings: \(report.frames), out of range: \(report.strayPositions)") }
    }
}
