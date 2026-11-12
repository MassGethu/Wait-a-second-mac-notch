import CoreGraphics
import Testing
@testable import IslandCore

@Suite struct CountdownTests {
    let start: Int64 = 1_000_000

    @Test func freshSessionShowsFullDuration() {
        let s = FocusSnapshot(topic: "Study DBMS", mode: .light, status: .active, plannedDurationMinutes: 25, startTimestamp: start)
        #expect(s.remainingMs(at: start) == 25 * 60_000)
        #expect(Clock.countdown(ms: s.remainingMs(at: start)) == "25:00")
        #expect(Clock.countdown(ms: s.remainingMs(at: start + 1)) == "25:00") // rounds up
        #expect(Clock.countdown(ms: s.remainingMs(at: start + 1000)) == "24:59")
    }

    @Test func pausedTimeIsNotCounted() {
        // Ran 10 min, paused 5 min earlier, resumed, then 2 more minutes.
        let s = FocusSnapshot(topic: "x", mode: .strict, status: .active, plannedDurationMinutes: 25,
                              startTimestamp: start, accumulatedPausedTime: 5 * 60_000)
        #expect(s.remainingMs(at: start + 17 * 60_000) == 13 * 60_000)
    }

    @Test func pausedSessionFreezes() {
        let pauseAt = start + 10 * 60_000
        let s = FocusSnapshot(topic: "x", mode: .light, status: .paused, plannedDurationMinutes: 25,
                              startTimestamp: start, pauseTimestamp: pauseAt)
        #expect(s.remainingMs(at: pauseAt) == 15 * 60_000)
        #expect(s.remainingMs(at: pauseAt + 3_600_000) == 15 * 60_000)
    }

    @Test func neverNegative() {
        let s = FocusSnapshot(topic: "x", mode: .light, status: .active, plannedDurationMinutes: 1, startTimestamp: start)
        #expect(s.remainingMs(at: start + 10 * 60_000) == 0)
        #expect(Clock.countdown(ms: 0) == "0:00")
    }

    @Test func clockFormats() {
        #expect(Clock.elapsed(ms: 270_999) == "4:30")
        #expect(Clock.elapsed(ms: 4_325_000) == "1:12:05")
        #expect(Clock.countdown(ms: 480 * 60_000) == "8:00:00")
        #expect(Clock.elapsed(ms: -5) == "0:00")
    }
}

@Suite struct NotchGeometryTests {
    // 13" MacBook Air style numbers (points): 1470 wide, notch ~ 185 x 32.
    let frame = CGRect(x: 0, y: 0, width: 1470, height: 956)

    @Test func notchIsBetweenTheTwoMenuBarStrips() {
        let g = NotchGeometry(frame: frame, safeAreaTop: 32,
                              leftArea: CGRect(x: 0, y: 924, width: 642.5, height: 32),
                              rightArea: CGRect(x: 827.5, y: 924, width: 642.5, height: 32))
        #expect(g.hasNotch)
        #expect(g.notch == CGRect(x: 642.5, y: 924, width: 185, height: 32))
        #expect(g.pillHeight == 32)
        let window = g.windowFrame(size: CGSize(width: 600, height: 160), screenFrame: frame)
        #expect(window.midX == 735)
        #expect(window.maxY == 956)
    }

    @Test func noNotchCentresAtTop() {
        let external = CGRect(x: 1470, y: 0, width: 1920, height: 1080)
        let g = NotchGeometry(frame: external, safeAreaTop: 0, leftArea: nil, rightArea: nil)
        #expect(!g.hasNotch)
        #expect(g.pillHeight == NotchGeometry.fallbackHeight)
        let window = g.windowFrame(size: CGSize(width: 600, height: 160), screenFrame: external)
        #expect(window.midX == external.midX)
        #expect(window.maxY == external.maxY)
    }
}
