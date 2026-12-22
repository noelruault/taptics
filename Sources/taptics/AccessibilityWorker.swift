import ApplicationServices
import TapticsCore

/// Moves windows and finds clickable things in other apps.
/// It is an actor because an app that is slow to answer must not hold up the main thread, which every key press passes through.
actor AccessibilityWorker {
    private struct Move {
        let window: AXUIElement
        let original: CGRect
        var latest: CGRect
    }

    private var moves: [Move] = []

    init() {
        // The system default of six seconds would make one frozen app block the next actions for that long.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
    }

    /// - Parameter screens: The usable part of each screen, from left to right, with a top left origin.
    func perform(_ command: WindowCommand, app: pid_t, screens: [CGRect]) {
        switch command {
        case .putBack: putBack(app: app)
        case .nextScreen: moveToScreen(by: 1, app: app, screens: screens)
        case .previousScreen: moveToScreen(by: -1, app: app, screens: screens)
        case .tileApp: arrange(app: app, screens: screens, with: Arrangement.tiled)
        case .stackApp: arrange(app: app, screens: screens, with: Arrangement.stacked)
        }
    }

    func apply(_ layout: Layout, app: pid_t, screens: [CGRect]) {
        guard let window = focusedWindow(of: app), let frame = window.frame,
            let screen = ScreenSpace.index(of: frame, among: screens)
        else { return }
        move(window, from: frame, to: layout.frame(for: frame, in: screens[screen]))
    }

    private func putBack(app: pid_t) {
        guard let window = focusedWindow(of: app), let index = moves.firstIndex(where: { $0.window == window }) else { return }
        window.setFrame(moves.remove(at: index).original)
    }

    private func moveToScreen(by offset: Int, app: pid_t, screens: [CGRect]) {
        guard screens.count > 1, let window = focusedWindow(of: app), let frame = window.frame,
            let current = ScreenSpace.index(of: frame, among: screens)
        else { return }
        let target = screens[(current + offset + screens.count) % screens.count]
        move(window, from: frame, to: Arrangement.carried(frame, from: screens[current], to: target))
    }

    private func arrange(app: pid_t, screens: [CGRect], with arrangement: (Int, CGRect) -> [CGRect]) {
        guard let front = focusedWindow(of: app)?.frame, let screen = ScreenSpace.index(of: front, among: screens) else { return }
        let windows = (AXUIElementCreateApplication(app).value(kAXWindowsAttribute) as? [AXUIElement] ?? []).filter {
            $0.value(kAXSubroleAttribute) as? String == kAXStandardWindowSubrole
                && $0.value(kAXMinimizedAttribute) as? Bool != true
        }
        for (window, target) in zip(windows, arrangement(windows.count, screens[screen])) {
            if let frame = window.frame { move(window, from: frame, to: target) }
        }
    }

    private func focusedWindow(of app: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(app)
        return app.element(kAXFocusedWindowAttribute) ?? app.element(kAXMainWindowAttribute)
    }

    private func move(_ window: AXUIElement, from frame: CGRect, to target: CGRect) {
        let known = moves.firstIndex { $0.window == window }
        window.setFrame(target)
        // Apps may refuse the exact size, so the result is read back instead of assumed.
        let latest = window.frame ?? target
        if let known, moves[known].latest == frame {
            moves[known].latest = latest
        } else {
            // The window is new here, or was moved by hand since, and that place is the one worth going back to.
            if let known { moves.remove(at: known) }
            moves.append(Move(window: window, original: frame, latest: latest))
        }
        if moves.count > 100 { moves.removeFirst() }
    }

    private static let clickableRoles: Set<String> = [
        kAXButtonRole, "AXLink", kAXCheckBoxRole, kAXRadioButtonRole, kAXPopUpButtonRole, kAXMenuButtonRole,
        kAXMenuBarItemRole, kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, kAXSliderRole, kAXDisclosureTriangleRole,
        kAXCellRole,
    ]

    /// Frames of the clickable things in the front window and the menu bar, nearest to the root first.
    func clickableFrames(app: pid_t, screens: [CGRect], within limit: Duration = .milliseconds(1500)) -> [CGRect] {
        let deadline = ContinuousClock.now + limit
        let root = AXUIElementCreateApplication(app)
        let everywhere = screens.reduce(CGRect.null) { $0.union($1) }
        var queue: [(element: AXUIElement, visible: CGRect)] = [focusedWindow(of: app), root.element(kAXMenuBarAttribute)]
            .compactMap { $0.map { ($0, everywhere) } }
        var found: [CGRect] = []
        var seen: Set<String> = []
        var next = 0
        while next < queue.count, found.count < HintSession.limit, ContinuousClock.now < deadline {
            let (element, visible) = queue[next]
            next += 1
            let node = element.node()
            var visibleToChildren = visible
            if let frame = node.frame {
                let shown = frame.intersection(visible)
                if node.role == kAXScrollAreaRole { visibleToChildren = shown }
                if let role = node.role, Self.clickableRoles.contains(role), node.isEnabled, shown.width > 4, shown.height > 4,
                    // A link often wraps a button of the same size, and one label is enough for both.
                    seen.insert("\(Int(shown.midX)),\(Int(shown.midY))").inserted
                {
                    found.append(shown)
                }
            }
            if !visibleToChildren.isEmpty { queue += node.children.map { ($0, visibleToChildren) } }
        }
        return found
    }
}

extension AXUIElement {
    fileprivate struct Node {
        var role: String?
        var frame: CGRect?
        var isEnabled: Bool
        var children: [AXUIElement]
    }

    fileprivate func value(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success ? value : nil
    }

    fileprivate func element(_ attribute: String) -> AXUIElement? {
        guard let value = value(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    fileprivate var frame: CGRect? { Self.frame(position: value(kAXPositionAttribute), size: value(kAXSizeAttribute)) }

    /// Reads everything in one message, because each one is a round trip to the other app.
    fileprivate func node() -> Node {
        let names = [kAXRoleAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXEnabledAttribute, kAXChildrenAttribute]
        var result: CFArray?
        AXUIElementCopyMultipleAttributeValues(self, names as CFArray, AXCopyMultipleAttributeOptions(), &result)
        guard let values = result as? [CFTypeRef], values.count == names.count else {
            return Node(role: nil, frame: nil, isEnabled: false, children: [])
        }
        return Node(
            role: values[0] as? String, frame: Self.frame(position: values[1], size: values[2]),
            isEnabled: values[3] as? Bool ?? true, children: values[4] as? [AXUIElement] ?? [])
    }

    private static func frame(position: CFTypeRef?, size: CFTypeRef?) -> CGRect? {
        guard let position, let size, CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var frame = CGRect.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &frame.origin),
            AXValueGetValue(size as! AXValue, .cgSize, &frame.size)
        else { return nil }
        return frame
    }

    fileprivate func setFrame(_ frame: CGRect) {
        // The first resize makes room for the move, and the second one repeats what the old screen may have cut short.
        set(frame.size, .cgSize, kAXSizeAttribute)
        set(frame.origin, .cgPoint, kAXPositionAttribute)
        set(frame.size, .cgSize, kAXSizeAttribute)
    }

    private func set<Value>(_ value: Value, _ type: AXValueType, _ attribute: String) {
        guard let value = withUnsafePointer(to: value, { AXValueCreate(type, $0) }) else { return }
        AXUIElementSetAttributeValue(self, attribute as CFString, value)
    }
}
