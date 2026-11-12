import Foundation

/// The extension's current scroll stretch (`IslandDoomscroll` in `islandBridge.ts`).
public struct Doomscroll: Decodable, Equatable, Sendable {
    public enum Platform: String, Decodable, Sendable { case reels = "REELS", shorts = "SHORTS" }

    public var platform: Platform
    public var stretchId: String
    public var videos: Int
    /// Confirmed viewer time in this stretch, up to `since`.
    public var viewerMs: Int64
    /// When the viewer was last confirmed on screen; nil while away (inside the 20 s grace period).
    public var since: Int64?
    public var todayVideos: Int
    public var todayViewerMs: Int64

    public init(platform: Platform, stretchId: String, videos: Int, viewerMs: Int64, since: Int64?,
                todayVideos: Int, todayViewerMs: Int64) {
        self.platform = platform; self.stretchId = stretchId; self.videos = videos; self.viewerMs = viewerMs
        self.since = since; self.todayVideos = todayVideos; self.todayViewerMs = todayViewerMs
    }

    /// The extension confirms the viewer every 5 s; after its 15 s lease the viewer is gone
    /// (e.g. Chrome quit), so stop showing live time instead of running on.
    public static let staleAfterMs: Int64 = 15_000

    public func isViewing(at nowMs: Int64) -> Bool {
        guard let since else { return false }
        return nowMs - since <= Self.staleAfterMs
    }

    private func liveMs(at nowMs: Int64) -> Int64 {
        guard let since, isViewing(at: nowMs) else { return 0 }
        return max(0, nowMs - since)
    }

    public func stretchMs(at nowMs: Int64) -> Int64 { viewerMs + liveMs(at: nowMs) }
    public func todayMs(at nowMs: Int64) -> Int64 { todayViewerMs + liveMs(at: nowMs) }

    /// "1 reel", "12 reels", "1 short".
    public func count(_ n: Int) -> String {
        let noun = platform == .reels ? "reel" : "short"
        return "\(n) \(noun)\(n == 1 ? "" : "s")"
    }
}

/// Decides when to play "+1" (Android `ShortVideoIsland.render` rule): only for a later video in
/// the same stretch while it's on screen. Entering, coming back or starting a new stretch is not a "+1".
public struct PlusOneDetector: Sendable {
    private var stretchId: String?
    private var videos = 0

    public init() {}

    public mutating func update(_ d: Doomscroll?, nowMs: Int64) -> Bool {
        guard let d else { stretchId = nil; videos = 0; return false }
        defer { stretchId = d.stretchId; videos = d.videos }
        return d.isViewing(at: nowMs) && d.stretchId == stretchId && videos > 0 && d.videos > videos
    }
}

public enum Quiet {
    /// "Quiet · 24 min" for the Continue Anyway quiet period; nil when none is running.
    public static func label(until: Int64?, nowMs: Int64) -> String? {
        guard let until, until > nowMs else { return nil }
        let minutes = (until - nowMs + 59_999) / 60_000   // round up: "1 min" until it's over
        return "Quiet · \(minutes) min"
    }
}
