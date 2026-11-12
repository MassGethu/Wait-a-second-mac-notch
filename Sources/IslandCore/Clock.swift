/// Text formatting shared by the island's countdown and doomscroll timers.
public enum Clock {
    /// A countdown rounds **up**, so a fresh 25-minute session reads "25:00", not "24:59",
    /// and it only reads "0:00" once time is really up. Same rule as the extension's `clock()`.
    public static func countdown(ms: Int64) -> String {
        format(seconds: (max(0, ms) + 999) / 1000)
    }

    /// Time spent rounds **down** (like a stopwatch), matching the Android island's `FocusFormat.clock`.
    public static func elapsed(ms: Int64) -> String {
        format(seconds: max(0, ms) / 1000)
    }

    /// "45m" or "1h 12m": whole minutes, rounded down (the phone's `FocusFormat.duration`).
    public static func duration(ms: Int64) -> String { minutes(Int(max(0, ms) / 60_000)) }

    public static func minutes(_ minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(max(0, minutes))m"
    }

    /// "4:30", "25:00", or "1:12:05" once an hour is reached.
    static func format(seconds: Int64) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        func two(_ n: Int64) -> String { n < 10 ? "0\(n)" : "\(n)" }
        return h > 0 ? "\(h):\(two(m)):\(two(s))" : "\(m):\(two(s))"
    }
}
