import Foundation
import Testing
@testable import IslandCore

@Suite struct DoomscrollTests {
    let t: Int64 = 1_762_950_000_000

    func stretch(_ id: String = "s1", videos: Int, since: Int64?) -> Doomscroll {
        Doomscroll(platform: .reels, stretchId: id, videos: videos, viewerMs: 10_000, since: since,
                   todayVideos: 40 + videos, todayViewerMs: 600_000)
    }

    @Test func plusOneOnlyForALaterVideoInTheSameStretchOnScreen() {
        var detector = PlusOneDetector()
        // (snapshot, now, expected "+1"?, why). #expect can't call a mutating method, so run them in a loop.
        let steps: [(Doomscroll?, Int64, Bool, String)] = [
            (stretch(videos: 1, since: t), t, false, "entering is not a +1"),
            (stretch(videos: 1, since: t + 5000), t + 5000, false, "heartbeat"),
            (stretch(videos: 2, since: t + 6000), t + 6000, true, "next clip"),
            (stretch(videos: 2, since: nil), t + 7000, false, "away"),
            (stretch(videos: 3, since: t + 9000), t + 9000, true, "back within grace, next clip"),
            (stretch("s2", videos: 1, since: t + 60_000), t + 60_000, false, "new stretch"),
            (nil, t + 61_000, false, "no stretch"),
            (stretch("s2", videos: 2, since: t + 62_000), t + 62_000, false,
             "after the island lost the stretch, the next snapshot is a fresh start"),
        ]
        for (snapshot, now, expected, why) in steps {
            let fired = detector.update(snapshot, nowMs: now)
            #expect(fired == expected, Comment(rawValue: why))
        }
    }

    @Test func liveTimeStopsWhenAwayOrStale() {
        let d = stretch(videos: 3, since: t)
        #expect(d.stretchMs(at: t + 4000) == 14_000)
        #expect(d.todayMs(at: t + 4000) == 604_000)
        #expect(d.isViewing(at: t + Doomscroll.staleAfterMs))
        #expect(!d.isViewing(at: t + Doomscroll.staleAfterMs + 1), "Chrome stopped confirming")
        #expect(d.stretchMs(at: t + 60_000) == 10_000)
        #expect(stretch(videos: 3, since: nil).stretchMs(at: t) == 10_000)
    }

    @Test func counts() {
        #expect(stretch(videos: 1, since: nil).count(1) == "1 reel")
        #expect(stretch(videos: 1, since: nil).count(12) == "12 reels")
        var shorts = stretch(videos: 1, since: nil)
        shorts.platform = .shorts
        #expect(shorts.count(1) == "1 short")
    }

    @Test func quietLabelRoundsUpAndDisappears() {
        #expect(Quiet.label(until: t + 24 * 60_000, nowMs: t) == "Quiet · 24 min")
        #expect(Quiet.label(until: t + 23 * 60_000 + 1, nowMs: t) == "Quiet · 24 min")
        #expect(Quiet.label(until: t + 1000, nowMs: t) == "Quiet · 1 min")
        #expect(Quiet.label(until: t, nowMs: t) == nil)
        #expect(Quiet.label(until: nil, nowMs: t) == nil)
    }

    /// The exact shape the extension's islandSnapshot() sends with a stretch and a quiet period.
    @Test func decodesDoomscrollSnapshot() throws {
        let json = #"""
        {"v":1,"type":"SNAPSHOT","sentAt":1762950006000,"session":null,"quickStart":null,"quietUntil":1762951800000,"trackingEnabled":true,
         "doomscroll":{"platform":"SHORTS","stretchId":"1762950000000-4","videos":3,"viewerMs":5000,"since":1762950005000,
                       "todayVideos":3,"todayViewerMs":5000}}
        """#
        let snap = try #require(IslandSnapshot.decode(Data(json.utf8)))
        #expect(snap.doomscroll?.platform == .shorts)
        #expect(snap.doomscroll?.videos == 3)
        #expect(snap.quietUntil == 1_762_951_800_000)
        #expect(snap.trackingEnabled == true)
        let away = #"{"v":1,"type":"SNAPSHOT","sentAt":1,"session":null,"quickStart":null,"quietUntil":null,"doomscroll":{"platform":"REELS","stretchId":"x","videos":2,"viewerMs":1,"since":null,"todayVideos":2,"todayViewerMs":1}}"#
        #expect(IslandSnapshot.decode(Data(away.utf8))?.doomscroll?.since == nil)
    }
}
