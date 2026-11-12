import Foundation

// Insights for the Mac window, ported from the phone (Android `core/insights/Insights.kt`).
// Browser numbers come from the extension (`IslandStats`); screen time from `UsageLog`.

/// Android `DoomscrollTrend`, from the extension's per-day Reels/Shorts totals.
public struct DoomscrollTrend: Equatable, Sendable {
    /// Oldest first, ending today.
    public var days: [IslandStats.Day]
    public var weekVideos: Int
    public var previousWeekVideos: Int
    /// Signed percent change vs the previous 7 days; nil without a previous week.
    public var changePercent: Int?
    public var secondsPerVideo: Int?
    public var averageStretchMs: Int64?
    /// Videos per local hour over the last 14 days.
    public var hourly: [Int]
    public var peakHour: Int?
    /// Share (0–100) of this week's videos watched during focus sessions.
    public var inFocusPercent: Int?

    public static let minHourlyVideos = 10

    public init(stats: IslandStats) {
        let all = stats.days
        days = all
        let week = all.suffix(7), previous = all.dropLast(7).suffix(7)
        weekVideos = week.reduce(0) { $0 + $1.videos }
        previousWeekVideos = previous.reduce(0) { $0 + $1.videos }
        changePercent = previousWeekVideos > 0
            ? Int((Double(weekVideos - previousWeekVideos) * 100 / Double(previousWeekVideos)).rounded()) : nil
        let videos = all.reduce(0) { $0 + $1.videos }
        let viewerMs = all.reduce(Int64(0)) { $0 + $1.viewerMs }
        let episodes = all.reduce(0) { $0 + $1.reels.episodes + $1.shorts.episodes }
        secondsPerVideo = videos > 0 ? Int(viewerMs / Int64(videos) / 1000) : nil
        averageStretchMs = episodes > 0 ? viewerMs / Int64(episodes) : nil
        var hours = Array(repeating: 0, count: 24)
        for day in all.suffix(14) { for (h, n) in day.scrollHours.prefix(24).enumerated() { hours[h] += n } }
        hourly = hours
        let total = hours.reduce(0, +)
        peakHour = total >= Self.minHourlyVideos ? hours.indices.max { hours[$0] < hours[$1] } : nil
        let inFocus = week.reduce(0) { $0 + $1.reels.inFocusVideos + $1.shorts.inFocusVideos }
        inFocusPercent = weekVideos > 0 ? Int((Double(inFocus) * 100 / Double(weekVideos)).rounded()) : nil
    }
}

public enum InsightKind: String, Sendable, CaseIterable {
    case regainedWeek, scrollTrend, lateNight, screenPace, peakScrollHour, temptingApp,
         topAppShare, bestFocusDay, pickups, firstPickup
}

/// One rule-based observation; the window formats its text from `kind` and `numbers`.
/// `label` holds a bundle identifier, "SITE/SECTION" or a day key, depending on the kind.
public struct Insight: Equatable, Sendable {
    public var kind: InsightKind
    public var priority: Int
    public var numbers: [Int64]
    public var label: String?
    public var spark: [Int64]
}

public struct InsightInput: Sendable {
    public var today: String
    /// Local minutes since midnight now, for "by this time of day" comparisons.
    public var minuteOfDay: Int
    public var stats: IslandStats?
    public var mac: [String: MacDay]
    public var days: Days

    public init(today: String, minuteOfDay: Int, stats: IslandStats?, mac: [String: MacDay], days: Days = Days()) {
        self.today = today; self.minuteOfDay = minuteOfDay; self.stats = stats; self.mac = mac; self.days = days
    }
}

public enum InsightEngine {
    /// The phone shows up to 4 cards plus the regained hero; the engine ranks 5 like Android.
    public static let maxInsights = 5
    static let lateNightMinMs: Int64 = 15 * 60_000
    static let paceMinDiffMs: Int64 = 15 * 60_000

    public static func build(_ input: InsightInput) -> [Insight] {
        let rules: [(InsightInput) -> Insight?] = [regained, scrollTrend, lateNight, screenPace, peakHour,
                                                   tempting, topApp, bestFocus, pickups, firstPickup]
        return Array(rules.compactMap { $0(input) }.sorted { $0.priority > $1.priority }.prefix(maxInsights))
    }

    private static func key(_ input: InsightInput, back: Int) -> String { input.days.adding(-back, to: input.today) }
    private static func browser(_ input: InsightInput, back: Int) -> IslandStats.Day? { input.stats?.day(key(input, back: back)) }

    private static func regained(_ input: InsightInput) -> Insight? {
        let week = (0...6).compactMap { browser(input, back: $0) }
        let ms = week.reduce(Int64(0)) { $0 + $1.regainedMs }
        guard ms > 0 else { return nil }
        let spark = (0...6).reversed().map { browser(input, back: $0)?.regainedMs ?? 0 }
        return Insight(kind: .regainedWeek, priority: 100, numbers: [ms, Int64(week.reduce(0) { $0 + $1.regainedRedirects })], spark: spark)
    }

    private static func scrollTrend(_ input: InsightInput) -> Insight? {
        guard let stats = input.stats else { return nil }
        let trend = DoomscrollTrend(stats: stats)
        guard let change = trend.changePercent, abs(change) >= 10 else { return nil }
        return Insight(kind: .scrollTrend, priority: change < 0 ? 85 : 70, numbers: [Int64(change), Int64(trend.weekVideos)],
                       spark: trend.days.suffix(14).map { Int64($0.videos) })
    }

    /// Last night = yesterday 23:00 to today 05:00.
    private static func lateNight(_ input: InsightInput) -> Insight? {
        let ms = (input.mac[key(input, back: 1)]?.hourly[23] ?? 0) + (input.mac[input.today]?.hourly[0..<5].reduce(0, +) ?? 0)
        guard ms >= lateNightMinMs, input.minuteOfDay >= 5 * 60 else { return nil }
        return Insight(kind: .lateNight, priority: 75, numbers: [ms],
                       spark: (0...6).reversed().map { input.mac[key(input, back: $0)]?.lateNightMs ?? 0 })
    }

    /// Screen time so far today vs your average by this time on previous days.
    private static func screenPace(_ input: InsightInput) -> Insight? {
        guard let today = input.mac[input.today] else { return nil }
        let history = (1...7).compactMap { input.mac[key(input, back: $0)] }.filter { $0.totalMs > 0 }
        guard history.count >= 3 else { return nil }
        let hour = input.minuteOfDay / 60
        func byNow(_ day: MacDay) -> Int64 {
            day.hourly.prefix(hour).reduce(0, +) + day.hourly[min(hour, 23)] * Int64(input.minuteOfDay % 60) / 60
        }
        let usual = history.map(byNow).reduce(0, +) / Int64(history.count)
        let diff = byNow(today) - usual
        guard usual > 0, abs(diff) >= paceMinDiffMs else { return nil }
        return Insight(kind: .screenPace, priority: diff < 0 ? 80 : 65, numbers: [diff, byNow(today)],
                       spark: history.reversed().map(\.totalMs) + [today.totalMs])
    }

    private static func peakHour(_ input: InsightInput) -> Insight? {
        guard let stats = input.stats else { return nil }
        let trend = DoomscrollTrend(stats: stats)
        guard let hour = trend.peakHour else { return nil }
        return Insight(kind: .peakScrollHour, priority: 60, numbers: [Int64(hour), Int64(trend.hourly.reduce(0, +))],
                       spark: trend.hourly.map(Int64.init))
    }

    private static func tempting(_ input: InsightInput) -> Insight? {
        var pulls: [String: Int] = [:]
        var attempts = 0
        for back in 0...6 {
            guard let day = browser(input, back: back) else { continue }
            attempts += day.attempts
            for (k, n) in day.pulls { pulls[k, default: 0] += n }
        }
        guard let top = pulls.max(by: { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }), top.value >= 3 else { return nil }
        return Insight(kind: .temptingApp, priority: 55, numbers: [Int64(top.value), Int64(attempts)], label: top.key, spark: [])
    }

    private static func topApp(_ input: InsightInput) -> Insight? {
        guard let today = input.mac[input.today], today.totalMs >= 30 * 60_000,
              let top = today.apps.max(by: { $0.value.foregroundMs < $1.value.foregroundMs }) else { return nil }
        let share = top.value.foregroundMs * 100 / today.totalMs
        guard share >= 30 else { return nil }
        return Insight(kind: .topAppShare, priority: 50, numbers: [share, top.value.foregroundMs, Int64(top.value.opens)], label: top.key, spark: [])
    }

    private static func bestFocus(_ input: InsightInput) -> Insight? {
        let week = (0...6).reversed().map { key(input, back: $0) }
        let focus = week.map { input.stats?.day($0)?.focusMs ?? 0 }
        let active = zip(week, focus).filter { $0.1 > 0 }
        guard active.count >= 2, let best = active.max(by: { $0.1 < $1.1 }) else { return nil }
        return Insight(kind: .bestFocusDay, priority: 45, numbers: [best.1], label: best.0, spark: focus)
    }

    /// Yesterday's (complete) pickups vs the days before it.
    private static func pickups(_ input: InsightInput) -> Insight? {
        guard let yesterday = input.mac[key(input, back: 1)], yesterday.pickups > 0 else { return nil }
        let before = (2...8).compactMap { input.mac[key(input, back: $0)]?.pickups }.filter { $0 > 0 }
        guard before.count >= 3 else { return nil }
        let usual = Double(before.reduce(0, +)) / Double(before.count)
        let percent = Int(((Double(yesterday.pickups) - usual) * 100 / usual).rounded())
        guard abs(percent) >= 15 else { return nil }
        return Insight(kind: .pickups, priority: 40, numbers: [Int64(yesterday.pickups), Int64(percent)], spark: [])
    }

    private static func firstPickup(_ input: InsightInput) -> Insight? {
        guard let today = input.mac[input.today]?.firstPickupMinute else { return nil }
        let before = (1...7).compactMap { input.mac[key(input, back: $0)]?.firstPickupMinute }
        guard before.count >= 3 else { return nil }
        let diff = today - Int((Double(before.reduce(0, +)) / Double(before.count)).rounded())
        guard abs(diff) >= 15 else { return nil }
        return Insight(kind: .firstPickup, priority: 35, numbers: [Int64(today), Int64(diff)], spark: [])
    }
}
