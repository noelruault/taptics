import AppKit
import TapticsCore

/// Shows a label over everything clickable, and clicks the one whose letters are typed.
@MainActor
final class HintOverlay {
    private var session = HintSession(count: 0)
    private var targets: [CGRect] = []
    private var panels: [NSPanel] = []
    private var expiry: Task<Void, Never>?
    private let onVisibilityChange: (Bool) -> Void

    init(onVisibilityChange: @escaping (Bool) -> Void) { self.onVisibilityChange = onVisibilityChange }

    var isVisible: Bool { !panels.isEmpty }

    /// - Parameter targets: Frames with a top left origin.
    func show(_ targets: [CGRect]) {
        hide()
        guard !targets.isEmpty else { return }
        self.targets = Array(targets.prefix(HintSession.limit))
        session = HintSession(count: self.targets.count)
        panels = NSScreen.screens.map(makePanel)
        redraw()
        panels.forEach { $0.orderFrontRegardless() }
        onVisibilityChange(true)
        // Typing is captured while the labels are up, so they must not be able to stay forever.
        expiry = Task {
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { hide() }
        }
    }

    func hide() {
        guard isVisible else { return }
        expiry?.cancel()
        panels.forEach { $0.orderOut(nil) }
        panels = []
        onVisibilityChange(false)
    }

    func type(_ key: KeyCode, _ character: Character?) {
        switch key {
        case Key.escape: hide()
        case Key.delete:
            session.eraseLast()
            redraw()
        default:
            guard let character else { return }
            if case .chosen(let index) = session.type(character) {
                let target = targets[index]
                hide()
                SyntheticInput.click(at: CGPoint(x: target.midX, y: target.midY))
            } else {
                redraw()
            }
        }
    }

    private func makePanel(for screen: NSScreen) -> NSPanel {
        let panel = NSPanel(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = HintView(origin: screen.topLeftFrame.origin)
        return panel
    }

    private func redraw() {
        let labels = zip(session.labels, targets).filter { $0.0.hasPrefix(session.typed) }
            .map { HintView.Label(text: $0.0.uppercased(), typed: session.typed.count, target: $0.1) }
        for case let view as HintView in panels.compactMap(\.contentView) { view.labels = labels }
    }
}

final class HintView: NSView {
    struct Label {
        var text: String
        var typed: Int
        var target: CGRect
    }

    var labels: [Label] = [] { didSet { needsDisplay = true } }
    private let origin: CGPoint

    init(origin: CGPoint) {
        self.origin = origin
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        for label in labels {
            let text = NSMutableAttributedString(
                string: label.text,
                attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.white])
            text.addAttribute(
                .foregroundColor, value: NSColor.white.withAlphaComponent(0.45), range: NSRange(location: 0, length: label.typed))
            let size = text.size()
            let box = CGRect(
                x: label.target.midX - origin.x - size.width / 2 - 5, y: label.target.midY - origin.y - size.height / 2 - 1,
                width: size.width + 10, height: size.height + 2)
            guard box.intersects(bounds) else { continue }
            NSColor(srgbRed: 0.11, green: 0.33, blue: 0.36, alpha: 0.95).setFill()
            NSBezierPath(roundedRect: box, xRadius: box.height / 2, yRadius: box.height / 2).fill()
            text.draw(at: CGPoint(x: box.minX + 5, y: box.minY + 1))
        }
    }
}

extension NSScreen {
    private static var mainScreenHeight: CGFloat { screens.first?.frame.height ?? 0 }

    var topLeftFrame: CGRect { ScreenSpace.flipped(frame, mainScreenHeight: Self.mainScreenHeight) }

    static var usableFrames: [CGRect] {
        screens.map { ScreenSpace.flipped($0.visibleFrame, mainScreenHeight: mainScreenHeight) }
            .sorted { ($0.minX, $0.minY) < ($1.minX, $1.minY) }
    }
}
