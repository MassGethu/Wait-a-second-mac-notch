import Foundation

/// The phone's Insights wording (Android `strings.xml`), adapted for the Mac ("on your Mac", "unlocks").
public enum InsightCopy {
    /// (big value, title, message) for one card.
    public static func text(_ insight: Insight, appName: (String) -> String, days: Days = Days()) -> (value: String, title: String, message: String) {
        let n = insight.numbers
        switch insight.kind {
        case .regainedWeek:
            return ("≈ \(Clock.duration(ms: n[0]))", "Time regained",
                    "From \(n[1]) Go \(n[1] == 1 ? "Back" : "Backs") this week. That time went back to your goal.")
        case .scrollTrend:
            let pct = abs(n[0])
            return n[0] < 0
                ? ("\(pct)%", "Less scrolling", "\(n[1]) reels & shorts this week, \(pct)% fewer than last week.")
                : ("\(pct)%", "More scrolling", "\(n[1]) reels & shorts this week, \(pct)% more than last week.")
        case .lateNight:
            return (Clock.duration(ms: n[0]), "Late night", "You were on your Mac for \(Clock.duration(ms: n[0])) after 11 pm last night.")
        case .screenPace:
            let d = Clock.duration(ms: abs(n[0]))
            return n[0] < 0
                ? (d, "Ahead of your habits", "\(d) less screen time than you usually have by this hour.")
                : (d, "Busy day on screen", "\(d) more screen time than you usually have by this hour.")
        case .peakScrollHour:
            let hour = hourLabel(Int(n[0]))
            return (hour, "Your scroll hour", "Most of your reels and shorts happen around \(hour).")
        case .temptingApp:
            let name = pullName(insight.label ?? "")
            return ("\(n[0])", "Biggest pull", "\(name) pulled you away \(n[0]) times this week.")
        case .topAppShare:
            return ("\(n[0])%", "Top app today",
                    "\(appName(insight.label ?? "")) took \(n[0])% of your screen time today (\(Clock.duration(ms: n[1]))).")
        case .bestFocusDay:
            let day = insight.label.flatMap { days.start($0) }?.formatted(.dateTime.weekday(.wide)) ?? "One day"
            return (Clock.duration(ms: n[0]), "Best focus day", "\(day) was your best focus day this week.")
        case .pickups:
            let pct = abs(n[1])
            return ("\(n[0])", "Unlocks",
                    "\(n[0]) unlocks yesterday, \(pct)% \(n[1] < 0 ? "fewer" : "more") than usual.")
        case .firstPickup:
            let diff = Clock.duration(ms: abs(n[1]) * 60_000)
            return (minuteLabel(Int(n[0])), "First unlock",
                    "You first unlocked your Mac \(diff) \(n[1] < 0 ? "earlier" : "later") than usual today.")
        }
    }

    /// "INSTAGRAM/REELS" → "Instagram Reels".
    public static func pullName(_ key: String) -> String {
        let parts = key.split(separator: "/").map(String.init)
        let site = parts.first == "INSTAGRAM" ? "Instagram" : "YouTube"
        let sections = ["REELS": "Reels", "SHORTS": "Shorts", "WATCH": "videos", "EXPLORE": "Explore", "FEED": "feed", "HOME": "home"]
        guard parts.count == 2, let section = sections[parts[1]] else { return site }
        return "\(site) \(section)"
    }

    /// "9 pm", "12 am".
    public static func hourLabel(_ hour: Int) -> String {
        let h = hour % 12 == 0 ? 12 : hour % 12
        return "\(h) \(hour < 12 ? "am" : "pm")"
    }

    /// Minutes after midnight → "7:05 am".
    public static func minuteLabel(_ minute: Int) -> String {
        let h = minute / 60, m = minute % 60
        return "\(h % 12 == 0 ? 12 : h % 12):\(m < 10 ? "0" : "")\(m) \(h < 12 ? "am" : "pm")"
    }

    /// "▼ 12%" / "▲ 12%".
    public static func change(_ percent: Int) -> String { percent <= 0 ? "▼ \(abs(percent))%" : "▲ \(percent)%" }
}
