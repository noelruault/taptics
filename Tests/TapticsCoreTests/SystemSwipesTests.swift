import Testing

@testable import TapticsCore

@Suite struct SystemSwipesTests {
    private func swipes(trackpad: [String: Int] = [:], dock: [String: Int] = [:]) -> SystemSwipes {
        SystemSwipes(trackpad: { trackpad[$0] }, dock: { dock[$0] })
    }

    @Test(arguments: 3...5) func aNewMacUsesEverySwipeButDown(fingers: Int) {
        let system = swipes()
        #expect(Direction.allCases.filter { system.contains(.swipe(fingers: fingers, $0)) } == [.left, .right, .up])
        #expect(!system.contains(.tap(fingers: fingers)))
    }

    @Test func aSwipeTurnedOffIsFree() {
        let system = swipes(trackpad: ["TrackpadThreeFingerHorizSwipeGesture": 0, "TrackpadFourFingerVertSwipeGesture": 0])
        #expect(!system.contains(.swipe(fingers: 3, .left)))
        #expect(system.contains(.swipe(fingers: 3, .up)))
        #expect(system.contains(.swipe(fingers: 4, .left)))
        #expect(!system.contains(.swipe(fingers: 4, .up)))
        #expect(!system.contains(.swipe(fingers: 5, .up)))
    }

    @Test func missionControlAndAppExposeHaveTheirOwnSwitches() {
        let system = swipes(dock: ["showMissionControlGestureEnabled": 0, "showAppExposeGestureEnabled": 1])
        #expect(!system.contains(.swipe(fingers: 3, .up)))
        #expect(system.contains(.swipe(fingers: 3, .down)))
    }
}
