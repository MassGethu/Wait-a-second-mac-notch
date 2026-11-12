import Foundation
import Testing
@testable import IslandCore

/// Ports of the phone's `InsightsTest`, fed by the extension's per-day stats.
@Suite struct InsightsTests {
    let days: Days = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return Days(calendar: c)
    }()
    let today = "2026-11-12"
    let min: Int64 = 60_000

    func stats(_ edit: (inout [IslandStats.Day]) -> Void) -> IslandStats {
        var d = days.range(ending: today, count: 30).map { IslandStats.Day(date: $0) }
        edit(&d)
        return IslandStats(sentAt: 0, days: d)
    }

    @Test func doomscrollTrendComparesWeeksAndFindsThePeakHour() {
        let s = stats { d in
            d[29].reels = .init(videos: 30, viewerMs: 10 * min, episodes: 1, inFocusVideos: 0)
            d[29].scrollHours[23] = 30
            d[28].shorts = .init(videos: 10, viewerMs: 5 * min, episodes: 1, inFocusVideos: 10)
            d[28].scrollHours[9] = 10
            d[21].reels = .init(videos: 60, viewerMs: 20 * min, episodes: 2, inFocusVideos: 60)
        }
        let trend = DoomscrollTrend(stats: s)
        #expect(trend.weekVideos == 40 && trend.previousWeekVideos == 60)
        #expect(trend.changePercent == -33)
        #expect(trend.peakHour == 23)
        #expect(trend.inFocusPercent == 25)
        #expect(trend.days.count == 30 && trend.days.last!.videos == 30)
        #expect(trend.averageStretchMs == 35 * min / 4)
        #expect(trend.secondsPerVideo == Int(35 * min / 100 / 1000))
    }

    @Test func noDataGivesNoInsights() {
        #expect(InsightEngine.build(InsightInput(today: today, minuteOfDay: 720, stats: stats { _ in }, mac: [:], days: days)).isEmpty)
        #expect(InsightEngine.build(InsightInput(today: today, minuteOfDay: 720, stats: nil, mac: [:], days: days)).isEmpty)
        #expect(DoomscrollTrend(stats: stats { _ in }).peakHour == nil)
    }

    @Test func insightsAreRankedAndLimited() {
        func mac(_ key: String, total: Int64, pickups: Int, late: Int64 = 0) -> MacDay {
            var d = MacDay(date: key)
            d.apps = ["ig": AppUsage(foregroundMs: total * 6 / 10, opens: 10), "yt": AppUsage(foregroundMs: total * 4 / 10, opens: 5)]
            d.hourly = (0..<24).map { $0 == 23 ? late : total / 24 }
            d.pickups = pickups; d.firstPickupMinute = 7 * 60
            return d
        }
        var macDays: [String: MacDay] = [:]
        for back in 1...7 { let k = days.adding(-back, to: today); macDays[k] = mac(k, total: 240 * min, pickups: 50, late: back == 1 ? 40 * min : 0) }
        macDays[today] = mac(today, total: 60 * min, pickups: 10)
        let s = stats { d in
            d[29].reels = .init(videos: 20, viewerMs: 10 * min, episodes: 1, inFocusVideos: 0)
            d[20].reels = .init(videos: 80, viewerMs: 30 * min, episodes: 2, inFocusVideos: 0)
            d[29].attempts = 3; d[29].pulls = ["INSTAGRAM/REELS": 3]
            d[29].regainedMs = 8 * min; d[29].regainedRedirects = 1
            d[29].focusMs = 30 * min; d[27].focusMs = 90 * min
        }
        let insights = InsightEngine.build(InsightInput(today: today, minuteOfDay: 720, stats: s, mac: macDays, days: days))
        #expect(insights.count == InsightEngine.maxInsights)
        #expect(insights.first?.kind == .regainedWeek)
        #expect(insights.map(\.priority) == insights.map(\.priority).sorted(by: >))
        let kinds = Set(insights.map(\.kind))
        #expect(kinds.contains(.scrollTrend))   // 20 vs 80 → -75%
        #expect(kinds.contains(.lateNight))     // 40 min after 23:00 yesterday
        #expect(kinds.contains(.screenPace))    // 60 min vs ~120 min by noon
    }

    @Test func temptingAppAndBestFocusDay() {
        let s = stats { d in
            d[29].pulls = ["YOUTUBE/WATCH": 2, "INSTAGRAM/REELS": 1]; d[29].attempts = 3
            d[27].pulls = ["YOUTUBE/WATCH": 2]; d[27].attempts = 2
            d[29].focusMs = 20 * min; d[26].focusMs = 50 * min
        }
        let insights = InsightEngine.build(InsightInput(today: today, minuteOfDay: 720, stats: s, mac: [:], days: days))
        let pull = insights.first { $0.kind == .temptingApp }
        #expect(pull?.label == "YOUTUBE/WATCH" && pull?.numbers == [4, 5])
        let best = insights.first { $0.kind == .bestFocusDay }
        #expect(best?.label == days.adding(-3, to: today) && best?.numbers == [50 * min])
    }
}
