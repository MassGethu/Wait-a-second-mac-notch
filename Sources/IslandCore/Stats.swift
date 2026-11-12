import Foundation

/// Extension → Mac window: 30 local days of counts (`islandStats()` in `src/shared/islandStats.ts`).
/// Counts, durations and local dates only: no URLs, titles, tab or message identifiers.
public struct IslandStats: Decodable, Equatable, Sendable {
    public struct PlatformDay: Decodable, Equatable, Sendable {
        public var videos: Int
        public var viewerMs: Int64
        public var episodes: Int
        public var inFocusVideos: Int
        public init(videos: Int = 0, viewerMs: Int64 = 0, episodes: Int = 0, inFocusVideos: Int = 0) {
            self.videos = videos; self.viewerMs = viewerMs; self.episodes = episodes; self.inFocusVideos = inFocusVideos
        }
    }
    public struct Day: Decodable, Equatable, Sendable {
        public var date: String
        public var focusMs: Int64
        public var attempts: Int
        public var redirects: Int
        public var retyped: Int
        public var dmCheckins: Int
        public var dmWork: Int
        public var dmReturned: Int
        public var lightSessions: Int
        public var strictSessions: Int
        public var youtube: Int
        public var instagram: Int
        /// Attempts per "SITE/SECTION", e.g. "INSTAGRAM/REELS".
        public var pulls: [String: Int]
        public var regainedMs: Int64
        public var regainedRedirects: Int
        public var videosSkipped: Int
        public var reels: PlatformDay
        public var shorts: PlatformDay
        public var scrollHours: [Int]

        public init(date: String, focusMs: Int64 = 0, attempts: Int = 0, redirects: Int = 0, retyped: Int = 0,
                    dmCheckins: Int = 0, dmWork: Int = 0, dmReturned: Int = 0, lightSessions: Int = 0, strictSessions: Int = 0,
                    youtube: Int = 0, instagram: Int = 0, pulls: [String: Int] = [:], regainedMs: Int64 = 0,
                    regainedRedirects: Int = 0, videosSkipped: Int = 0, reels: PlatformDay = .init(), shorts: PlatformDay = .init(),
                    scrollHours: [Int] = Array(repeating: 0, count: 24)) {
            self.date = date; self.focusMs = focusMs; self.attempts = attempts; self.redirects = redirects; self.retyped = retyped
            self.dmCheckins = dmCheckins; self.dmWork = dmWork; self.dmReturned = dmReturned
            self.lightSessions = lightSessions; self.strictSessions = strictSessions; self.youtube = youtube; self.instagram = instagram
            self.pulls = pulls; self.regainedMs = regainedMs; self.regainedRedirects = regainedRedirects; self.videosSkipped = videosSkipped
            self.reels = reels; self.shorts = shorts; self.scrollHours = scrollHours
        }

        public var videos: Int { reels.videos + shorts.videos }
        public var viewerMs: Int64 { reels.viewerMs + shorts.viewerMs }
    }
    public struct Regained: Decodable, Equatable, Sendable {
        public var shortFormMs: Int64
        public var otherMs: Int64
        public var personalShortForm: Bool
        public var personalOther: Bool
        public init(shortFormMs: Int64 = 8 * 60_000, otherMs: Int64 = 8 * 60_000, personalShortForm: Bool = false, personalOther: Bool = false) {
            self.shortFormMs = shortFormMs; self.otherMs = otherMs; self.personalShortForm = personalShortForm; self.personalOther = personalOther
        }
    }

    public var v: Int
    public var type: String
    public var sentAt: Int64
    public var goal: String?
    public var trackingEnabled: Bool
    /// Oldest first, ending today.
    public var days: [Day]
    public var regained: Regained
    public var focusIntervals: [[Int64]]

    public init(sentAt: Int64, goal: String? = nil, trackingEnabled: Bool = true, days: [Day], regained: Regained = .init(),
                focusIntervals: [[Int64]] = []) {
        v = Bridge.protocolVersion; type = "STATS"
        self.sentAt = sentAt; self.goal = goal; self.trackingEnabled = trackingEnabled; self.days = days
        self.regained = regained; self.focusIntervals = focusIntervals
    }

    public static func decode(_ data: Data) -> IslandStats? {
        guard let stats = try? JSONDecoder().decode(IslandStats.self, from: data),
              stats.v == Bridge.protocolVersion, stats.type == "STATS" else { return nil }
        return stats
    }

    public func day(_ key: String) -> Day? { days.first { $0.date == key } }

    /// Focus intervals as ranges, for screen time during focus.
    public var focusRanges: [ClosedRange<Int64>] {
        focusIntervals.compactMap { $0.count == 2 && $0[1] >= $0[0] ? $0[0]...$0[1] : nil }
    }
}
