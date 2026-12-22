import CoreGraphics
import Testing

@testable import TapticsCore

/// Starts away from zero, like a second screen under a menu bar.
private let screen = CGRect(x: 1000, y: 30, width: 1200, height: 800)
private let window = CGRect(x: 1100, y: 130, width: 400, height: 300)

@Suite struct LayoutTests {
    @Test(arguments: [
        (Layout.fill, CGRect(x: 1000, y: 30, width: 1200, height: 800)),
        (.halfLeft, CGRect(x: 1000, y: 30, width: 600, height: 800)),
        (.halfRight, CGRect(x: 1600, y: 30, width: 600, height: 800)),
        (.halfTop, CGRect(x: 1000, y: 30, width: 1200, height: 400)),
        (.halfBottom, CGRect(x: 1000, y: 430, width: 1200, height: 400)),
        (.halfMiddle, CGRect(x: 1300, y: 30, width: 600, height: 800)),
        (.quarterBottomRight, CGRect(x: 1600, y: 430, width: 600, height: 400)),
        (.thirdMiddle, CGRect(x: 1400, y: 30, width: 400, height: 800)),
        (.twoThirdsRight, CGRect(x: 1400, y: 30, width: 800, height: 800)),
        (.columnFour, CGRect(x: 1900, y: 30, width: 300, height: 800)),
        (.threeColumnsRight, CGRect(x: 1300, y: 30, width: 900, height: 800)),
        (.sixthBottomMiddle, CGRect(x: 1400, y: 430, width: 400, height: 400)),
        (.roomy, CGRect(x: 1075, y: 80, width: 1050, height: 700)),
        (.fullHeight, CGRect(x: 1100, y: 30, width: 400, height: 800)),
        (.centred, CGRect(x: 1400, y: 280, width: 400, height: 300)),
        (.grow, CGRect(x: 1063, y: 105, width: 475, height: 350)),
        (.shrink, CGRect(x: 1138, y: 155, width: 325, height: 250)),
    ]) func placesTheWindow(layout: Layout, expected: CGRect) {
        #expect(layout.frame(for: window, in: screen) == expected)
    }

    /// 1367 divides by neither 2, 3 nor 4, which is where naive rounding leaves gaps and overlaps.
    @Test(arguments: [
        [Layout.halfLeft, .halfRight], [.halfTop, .halfBottom], [.thirdLeft, .thirdMiddle, .thirdRight],
        [.twoThirdsLeft, .thirdRight], [.thirdLeft, .twoThirdsRight], [.columnOne, .columnTwo, .columnThree, .columnFour],
        [.threeColumnsLeft, .columnFour], [.columnOne, .threeColumnsRight],
        [.quarterTopLeft, .quarterTopRight, .quarterBottomLeft, .quarterBottomRight],
        [.sixthTopLeft, .sixthTopMiddle, .sixthTopRight, .sixthBottomLeft, .sixthBottomMiddle, .sixthBottomRight],
    ]) func setsCoverTheScreenExactly(set: [Layout]) {
        let odd = CGRect(x: -7, y: 25, width: 1367, height: 771)
        expectExactCover(set.map { $0.frame(for: window, in: odd) }, of: odd)
    }

    @Test func everyLayoutStaysOnScreenForAnyWindow() {
        let windows = [
            window, CGRect(x: -500, y: -500, width: 100, height: 100), CGRect(x: 0, y: 0, width: 5000, height: 5000),
        ]
        for layout in Layout.allCases where layout != .fullHeight {
            for window in windows {
                let frame = layout.frame(for: window, in: screen)
                #expect(screen.contains(frame), "\(layout) on \(window) gave \(frame)")
                #expect(frame.width > 0 && frame.height > 0)
            }
        }
    }

    @Test func growingStopsAtTheScreenAndShrinkingAtAMinimum() {
        var big = window, small = window
        for _ in 0..<40 {
            big = Layout.grow.frame(for: big, in: screen)
            small = Layout.shrink.frame(for: small, in: screen)
        }
        #expect(big == screen)
        #expect(small.size == CGSize(width: 150, height: 100))
    }

    @Test func everyLayoutIsOfferedOnceUnderItsOwnTitle() {
        let offered = Layout.groups.flatMap(\.layouts)
        #expect(offered.count == Layout.allCases.count)
        #expect(Set(offered) == Set(Layout.allCases))
        #expect(Set(offered.map(\.title)).count == offered.count)
    }
}

@Suite struct ArrangementTests {
    @Test(arguments: 1...11) func tilesCoverTheScreenExactly(count: Int) {
        let frames = Arrangement.tiled(count, in: screen)
        #expect(frames.count == count)
        expectExactCover(frames, of: screen)
    }

    @Test(arguments: [1, 2, 5, 40]) func stackedWindowsStepAndStayOnScreen(count: Int) {
        let frames = Arrangement.stacked(count, in: screen)
        #expect(frames.count == count)
        #expect(frames.allSatisfy { screen.insetBy(dx: -0.01, dy: -0.01).contains($0) && $0.width >= screen.width / 2 })
        #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.minX < $1.minX && $0.minY < $1.minY })
    }

    @Test func nothingToArrange() {
        #expect(Arrangement.tiled(0, in: screen).isEmpty)
        #expect(Arrangement.stacked(0, in: screen).isEmpty)
    }

    @Test func carryingKeepsTheShareOfTheScreen() {
        let half = CGRect(x: 1600, y: 30, width: 600, height: 800)
        let other = CGRect(x: -2000, y: 0, width: 2000, height: 1000)
        #expect(Arrangement.carried(half, from: screen, to: other) == CGRect(x: -1000, y: 0, width: 1000, height: 1000))
        #expect(Arrangement.carried(half, from: .zero, to: other) == other)
    }
}

@Suite struct ScreenSpaceTests {
    @Test func flippingTwiceGivesTheSameFrame() {
        let flipped = ScreenSpace.flipped(CGRect(x: 10, y: 0, width: 100, height: 50), mainScreenHeight: 900)
        #expect(flipped == CGRect(x: 10, y: 850, width: 100, height: 50))
        #expect(ScreenSpace.flipped(flipped, mainScreenHeight: 900) == CGRect(x: 10, y: 0, width: 100, height: 50))
    }

    @Test func picksTheScreenShowingMostOfTheWindow() {
        let screens = [CGRect(x: 0, y: 0, width: 1000, height: 800), CGRect(x: 1000, y: 0, width: 1000, height: 800)]
        #expect(ScreenSpace.index(of: CGRect(x: 900, y: 0, width: 400, height: 300), among: screens) == 1)
        #expect(ScreenSpace.index(of: CGRect(x: 700, y: 0, width: 400, height: 300), among: screens) == 0)
        #expect(ScreenSpace.index(of: CGRect(x: 5000, y: 0, width: 10, height: 10), among: screens) == 1)
        #expect(ScreenSpace.index(of: window, among: []) == nil)
    }
}

private func expectExactCover(_ frames: [CGRect], of screen: CGRect) {
    #expect(frames.reduce(0) { $0 + $1.width * $1.height } == screen.width * screen.height)
    #expect(frames.allSatisfy { screen.contains($0) })
    for (index, frame) in frames.enumerated() {
        #expect(frames.dropFirst(index + 1).allSatisfy { frame.intersection($0).isEmpty })
    }
}
