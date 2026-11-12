import Foundation

// Mac screen time, ported from the phone (Android `core/usage/PhoneUsage.kt`).
// Only app bundle identifiers, display names and times are recorded: never window titles or content.

public enum UsageEventType: String, Codable, Sendable {
    /// An app came to the front (Android APP_RESUMED).
    case appResumed
    /// The display slept, the screen locked, or the user switched away (Android SCREEN_OFF).
    case screenOff
    /// The display woke (Android SCREEN_ON). Counts as a pickup only when no unlocks are recorded.
    case screenOn
    /// The screen was unlocked (Android UNLOCK): a pickup.
    case unlock
}

public struct UsageEvent: Codable, Equatable, Sendable {
    public var time: Int64
    /// Bundle identifier for `appResumed`.
    public var app: String?
    public var type: UsageEventType
    public init(time: Int64, app: String? = nil, type: UsageEventType) {
        self.time = time; self.app = app; self.type = type
    }
}

public struct AppUsage: Codable, Equatable, Sendable {
    public var foregroundMs: Int64 = 0
    public var opens: Int = 0
    public init(foregroundMs: Int64 = 0, opens: Int = 0) { self.foregroundMs = foregroundMs; self.opens = opens }
}

/// One local calendar day of Mac use. Values are absolute, so re-aggregating never double counts.
public struct MacDay: Codable, Equatable, Sendable {
    public var date: String
    public var apps: [String: AppUsage] = [:]
    /// Foreground milliseconds per local hour 0...23.
    public var hourly: [Int64] = Array(repeating: 0, count: 24)
    public var pickups = 0
    /// Minutes after midnight of the first pickup at or after 04:00.
    public var firstPickupMinute: Int?
    public var longestMs: Int64 = 0
    public var longestApp: String?
    /// Foreground time that overlapped a focus session.
    public var focusMs: Int64 = 0

    public init(date: String) { self.date = date }

    public var totalMs: Int64 { apps.values.reduce(0) { $0 + $1.foregroundMs } }
    /// 23:00–05:00 of this date's hourly buckets.
    public var lateNightMs: Int64 { hourly[23] + hourly[0..<5].reduce(0, +) }
}

/// Local calendar days as "yyyy-MM-dd", the same keys the extension uses (`localDay`).
public struct Days: Sendable {
    public var calendar: Calendar
    public init(calendar: Calendar = .current) { self.calendar = calendar }

    public func key(_ ms: Int64) -> String { key(Date(ms: ms)) }
    public func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    public func start(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
    /// `key` moved by `days` (negative: earlier).
    public func adding(_ days: Int, to key: String) -> String {
        guard let start = start(key), let moved = calendar.date(byAdding: .day, value: days, to: start) else { return key }
        return self.key(moved)
    }
    /// Oldest first, `count` days ending with `last`.
    public func range(ending last: String, count: Int) -> [String] {
        (0..<count).reversed().map { adding(-$0, to: last) }
    }
}

public extension Date {
    init(ms: Int64) { self.init(timeIntervalSince1970: Double(ms) / 1000) }
}

/**
 * Turns raw usage events into per-day summaries. Pure and clock-injected (Android `UsageAggregator`).
 *
 * An app counts as foreground from the moment it comes to the front until another app does, the screen
 * turns off, or `nowMs`. Excluded apps (this app, the login window) end the previous app's time without
 * being counted themselves.
 */
public enum UsageAggregator {
    public static let firstPickupHour = 4

    public static func aggregate(_ events: [UsageEvent], from: String, until: String, nowMs: Int64,
                                 days: Days = Days(), excluded: Set<String> = [],
                                 focus: [ClosedRange<Int64>] = []) -> [String: MacDay] {
        guard let fromStart = days.start(from), let untilStart = days.start(until),
              let untilEnd = days.calendar.date(byAdding: .day, value: 1, to: untilStart) else { return [:] }
        let windowStart = fromStart.epochMs
        let windowEnd = min(untilEnd.epochMs, nowMs)
        var builders: [String: MacDay] = [:]
        var key = from
        while key <= until { builders[key] = MacDay(date: key); key = days.adding(1, to: key) }

        let sorted = events.sorted { $0.time < $1.time }
        let useScreenOn = !sorted.contains { $0.type == .unlock }
        var current: String?
        var since: Int64 = 0

        func credit(_ app: String, _ start: Int64, _ end: Int64) {
            let s = max(start, windowStart), e = min(end, windowEnd)
            guard e > s else { return }
            let first = days.key(s)
            if e - s > builders[first]?.longestMs ?? .max { builders[first]?.longestMs = e - s; builders[first]?.longestApp = app }
            var cursor = s
            while cursor < e {
                let date = Date(ms: cursor)
                let hourEnd = days.calendar.dateInterval(of: .hour, for: date)?.end.epochMs ?? e
                let piece = min(e, hourEnd)
                let inFocus = focus.reduce(Int64(0)) { $0 + max(0, min(piece, $1.upperBound) - max(cursor, $1.lowerBound)) }
                let day = days.key(cursor), hour = days.calendar.component(.hour, from: date)
                builders[day]?.apps[app, default: AppUsage()].foregroundMs += piece - cursor
                builders[day]?.hourly[hour] += piece - cursor
                builders[day]?.focusMs += inFocus
                cursor = piece
            }
        }
        func close(_ at: Int64) {
            guard let app = current else { return }
            credit(app, since, at)
            current = nil
        }

        for event in sorted {
            if event.time >= windowEnd { break }
            switch event.type {
            case .appResumed:
                guard let app = event.app, app != current else { continue }   // same app again: not a new open
                close(event.time)
                if excluded.contains(app) { continue }
                current = app; since = event.time
                if event.time >= windowStart { builders[days.key(event.time)]?.apps[app, default: AppUsage()].opens += 1 }
            case .screenOff:
                close(event.time)
            case .screenOn, .unlock:
                let counts = useScreenOn ? event.type == .screenOn : event.type == .unlock
                guard counts, event.time >= windowStart else { continue }
                let k = days.key(event.time)
                builders[k]?.pickups += 1
                let c = days.calendar.dateComponents([.hour, .minute], from: Date(ms: event.time))
                if builders[k]?.firstPickupMinute == nil, c.hour! >= firstPickupHour {
                    builders[k]?.firstPickupMinute = c.hour! * 60 + c.minute!
                }
            }
        }
        close(windowEnd)
        return builders
    }
}
