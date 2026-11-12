import Foundation

/// Mac screen-time storage, on this Mac only (`~/Library/Application Support/WaitaSecondIsland/usage/`).
///
/// Raw events are kept for `rawDays` so this week's numbers (including focus overlap) are always
/// recomputed exactly; older days are folded into saved `MacDay` summaries (like the phone's
/// `usage_days` table), kept for `retentionDays`. Files are owner-only.
public final class UsageLog {
    public static let rawDays = 8
    public static let retentionDays = 90

    public private(set) var events: [UsageEvent] = []
    public private(set) var summaries: [String: MacDay] = [:]
    /// Bundle identifier → display name, for showing apps.
    public private(set) var names: [String: String] = [:]

    private let directory: URL
    private let calendarDays: Days
    private var dirty = false

    public init(directory: URL, days: Days = Days()) {
        self.directory = directory
        self.calendarDays = days
        events = Self.read([UsageEvent].self, directory.appending(path: "events.json")) ?? []
        summaries = Self.read([String: MacDay].self, directory.appending(path: "days.json")) ?? [:]
        names = Self.read([String: String].self, directory.appending(path: "apps.json")) ?? [:]
    }

    public static func defaultDirectory(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appending(path: "Library/Application Support/WaitaSecondIsland/usage")
    }

    // MARK: Recording

    public func append(_ event: UsageEvent, name: String? = nil) {
        // Never reorder history: a clock moved backwards is clamped to the last event.
        var e = event
        if let last = events.last, e.time < last.time { e.time = last.time }
        events.append(e)
        if let app = e.app, let name, names[app] != name { names[app] = name }
        dirty = true
    }

    /// Call at launch with the last heartbeat: if the app stopped without a screen-off (crash, forced
    /// quit, power loss), the time after the heartbeat is unknown, so it isn't counted as use.
    public func recover(lastAlive: Int64?) {
        guard let alive = lastAlive, let last = events.last, last.type != .screenOff, alive >= last.time else { return }
        append(UsageEvent(time: alive, type: .screenOff))
    }

    // MARK: Reading

    /// Every day from `first` to today: saved summaries plus days recomputed from raw events.
    public func days(nowMs: Int64, focus: [ClosedRange<Int64>] = [], excluded: Set<String> = []) -> [String: MacDay] {
        var out = summaries
        let today = calendarDays.key(nowMs)
        let rawFirst = calendarDays.adding(-(Self.rawDays - 1), to: today)
        let firstEvent = events.first.map { calendarDays.key($0.time) } ?? today
        let from = min(max(firstEvent, rawFirst), today)
        for (key, day) in UsageAggregator.aggregate(events, from: from, until: today, nowMs: nowMs, days: calendarDays,
                                                    excluded: excluded, focus: focus) {
            out[key] = day
        }
        return out
    }

    // MARK: Maintenance

    /// Folds days older than `rawDays` into summaries, drops their raw events and old summaries, and saves.
    public func compact(nowMs: Int64, focus: [ClosedRange<Int64>] = [], excluded: Set<String> = []) {
        let today = calendarDays.key(nowMs)
        let cutoffKey = calendarDays.adding(-(Self.rawDays - 1), to: today)
        if let cutoff = calendarDays.start(cutoffKey)?.epochMs, let first = events.first, first.time < cutoff {
            let oldFirst = calendarDays.key(first.time)
            let lastOld = calendarDays.adding(-1, to: cutoffKey)
            for (key, day) in UsageAggregator.aggregate(events, from: oldFirst, until: lastOld, nowMs: cutoff, days: calendarDays,
                                                        excluded: excluded, focus: focus) where day.totalMs > 0 || day.pickups > 0 {
                summaries[key] = day
            }
            // Keep whatever was in front at the cutoff, just before it (so it isn't a new open).
            var current: String?
            for e in events where e.time < cutoff {
                switch e.type {
                case .appResumed: current = excluded.contains(e.app ?? "") ? nil : e.app
                case .screenOff: current = nil
                case .screenOn, .unlock: break
                }
            }
            events.removeAll { $0.time < cutoff }
            if let current { events.insert(UsageEvent(time: cutoff - 1, app: current, type: .appResumed), at: 0) }
            dirty = true
        }
        let keep = calendarDays.adding(-(Self.retentionDays - 1), to: today)
        let before = summaries.count
        summaries = summaries.filter { $0.key >= keep }
        if summaries.count != before { dirty = true }
        save()
    }

    public func save() {
        guard dirty else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            try write(events, "events.json")
            try write(summaries, "days.json")
            try write(names, "apps.json")
            dirty = false
        } catch {
            NSLog("[island] could not save screen time: %@", error.localizedDescription)
        }
    }

    private func write<T: Encodable>(_ value: T, _ name: String) throws {
        let url = directory.appending(path: name)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private static func read<T: Decodable>(_ type: T.Type, _ url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
