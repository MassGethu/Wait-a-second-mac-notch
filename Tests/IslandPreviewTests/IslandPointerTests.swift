import Foundation
import Testing
@testable import WaitaSecondIsland

@Suite struct IslandPointerTests {
    private let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
    private let drawer = CGRect(x: 353, y: 706, width: 920, height: 250)

    @Test func bodyControlsHoldThePanelWithoutCatchingHeaderOrOutsideClicks() {
        #expect(IslandPointerPolicy.isBodyClick(at: CGPoint(x: 1090, y: 730), in: drawer, headerHeight: 32))
        #expect(!IslandPointerPolicy.isBodyClick(at: CGPoint(x: 735, y: 944), in: drawer, headerHeight: 32))
        #expect(!IslandPointerPolicy.isBodyClick(at: CGPoint(x: 1090, y: 704), in: drawer, headerHeight: 32))
    }

    @Test func recentlyMovedDrawerGivesTheOldPointerPositionTimeToFollow() {
        let at = Date(timeIntervalSinceReferenceDate: 100)
        let point = CGPoint(x: 1100, y: 730)
        let newDrawer = CGRect(x: 505, y: 814, width: 460, height: 142)
        #expect(!IslandPointerPolicy.isNear(point, rect: newDrawer, screen: screen))
        #expect(IslandPointerPolicy.exitDelay(at: point, previousRect: drawer, screen: screen, resizedAt: at, now: at) == 0.42)
        #expect(IslandPointerPolicy.exitDelay(at: point, previousRect: drawer, screen: screen,
                                              resizedAt: at, now: at.addingTimeInterval(1)) == 0.25)
        #expect(IslandPointerPolicy.exitDelay(at: CGPoint(x: 100, y: 100), previousRect: drawer, screen: screen,
                                              resizedAt: at, now: at) == 0.25)
    }
}
