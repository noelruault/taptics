/// Which swipes macOS acts on, going by the user's Trackpad settings.
public struct SystemSwipes: Equatable, Sendable {
    private var inUse: Set<Gesture> = []

    /// - Parameters:
    ///   - trackpad: Reads a number from `com.apple.AppleMultitouchTrackpad`, where 0 means off.
    ///   - dock: Reads a number from `com.apple.dock`.
    public init(trackpad: (String) -> Int?, dock: (String) -> Int?) {
        // macOS stores a setting only once it was changed, so a missing one has the value of a new Mac.
        let missionControl = dock("showMissionControlGestureEnabled") != 0
        let appExpose = (dock("showAppExposeGestureEnabled") ?? 0) != 0
        // macOS has no settings for five fingers and treats them like four.
        for (fingers, name) in [(3, "Three"), (4, "Four"), (5, "Four")] {
            if trackpad("Trackpad\(name)FingerHorizSwipeGesture") != 0 {
                inUse.formUnion([.swipe(fingers: fingers, .left), .swipe(fingers: fingers, .right)])
            }
            if trackpad("Trackpad\(name)FingerVertSwipeGesture") != 0 {
                if missionControl { inUse.insert(.swipe(fingers: fingers, .up)) }
                if appExpose { inUse.insert(.swipe(fingers: fingers, .down)) }
            }
        }
    }

    public func contains(_ gesture: Gesture) -> Bool { inUse.contains(gesture) }
}
