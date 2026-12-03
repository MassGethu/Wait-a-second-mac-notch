import Foundation

/// The message contract with the Chrome extension (`src/shared/islandBridge.ts` there).
/// Keep the two in step; bump `protocolVersion` on both sides for breaking changes.
public enum Bridge {
    public static let protocolVersion = 1
    /// What this app can do, as one number. Raise it with each feature the extension depends on, and raise
    /// `MIN_ISLAND_BUILD` in the extension to match, so an island left running from an older build is
    /// reported as outdated instead of silently ignoring requests.
    ///  1: snapshots and commands · 2: Mac screen time (MAC_ACTIVITY), Apple model answers (AI_RESULT)
    public static let build = 2

    /// First frame on every connection: `{"v":1,"type":"HELLO","build":2}`.
    public static var hello: Data { Data(#"{"v":\#(protocolVersion),"type":"HELLO","build":\#(build)}"#.utf8) }
    public static let hostName = "com.waitasecond.island"

    /// `~/Library/Application Support/WaitaSecondIsland/island.sock`: the app listens, the host connects.
    /// `WAIT_A_SECOND_ISLAND_SOCKET` overrides it for tests (Chrome never sets it).
    public static func socketURL(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                                 environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let path = environment["WAIT_A_SECOND_ISLAND_SOCKET"], path.hasPrefix("/") { return URL(fileURLWithPath: path) }
        return home.appending(path: "Library/Application Support/WaitaSecondIsland/island.sock")
    }

    /// How long a host waits before reconnecting after the app closed its connection quickly
    /// (e.g. another Chrome profile's host is already connected): 1 s, 2 s, 4 s … up to 30 s.
    public static func reconnectDelay(attempt: Int) -> Double {
        min(30, pow(2, Double(max(0, min(attempt, 10)))))
    }
}

/// Extension → island.
public struct IslandSnapshot: Decodable, Equatable, Sendable {
    public struct QuickStart: Decodable, Equatable, Sendable {
        public var topic: String
        public var minutes: Double
        public var mode: FocusMode
    }
    public var v: Int
    public var type: String
    public var sentAt: Int64
    public var session: FocusSnapshot?
    public var quickStart: QuickStart?
    /// End of the Continue Anyway quiet period (epoch ms). Optional so older extensions still decode.
    public var quietUntil: Int64?
    /// The opt-in Reels/Shorts counter is on. Nil from older extensions (treated as unknown: no button).
    public var trackingEnabled: Bool?
    public var doomscroll: Doomscroll?
    /// A messaging check-in waiting in a visible Chrome tab (nil: none, or an older extension).
    public var dmCheckin: DmCheckin?

    /// Minutes only: the extension never sends message content, conversation or tab identifiers.
    public struct DmCheckin: Decodable, Equatable, Sendable {
        public var minutes: Int
        public init(minutes: Int) { self.minutes = minutes }
    }

    /// Today's glance. Reels/Shorts are nil while the counter is off.
    public struct Today: Decodable, Equatable, Sendable {
        public var focusMinutes: Int
        public var attempts: Int
        public var redirects: Int
        public var reels: Int?
        public var shorts: Int?
        public init(focusMinutes: Int = 0, attempts: Int = 0, redirects: Int = 0, reels: Int? = nil, shorts: Int? = nil) {
            self.focusMinutes = focusMinutes; self.attempts = attempts; self.redirects = redirects; self.reels = reels; self.shorts = shorts
        }
    }
    public var today: Today?

    public struct NextSchedule: Decodable, Equatable, Sendable {
        public var name: String
        public var at: Int64
        public var minutes: Double
        public var mode: FocusMode
        public init(name: String, at: Int64, minutes: Double, mode: FocusMode) {
            self.name = name; self.at = at; self.minutes = minutes; self.mode = mode
        }
    }
    public var nextSchedule: NextSchedule?

    /// The active session was started by a schedule; Skip ends it until `skipUntil` (Strict too).
    public struct Scheduled: Decodable, Equatable, Sendable {
        public var name: String
        public var skipUntil: Int64
        public init(name: String, skipUntil: Int64) { self.name = name; self.skipUntil = skipUntil }
    }
    public var scheduled: Scheduled?

    /// An intervention is showing in Chrome (or a Strict reset is running). The decision stays in Chrome.
    public struct Intervention: Decodable, Equatable, Sendable {
        public var site: String
        public var section: String
        public var resetting: Bool
        /// Stop showing it after this (the extension assumes it's gone, or the reset ends).
        public var until: Int64
        public init(site: String, section: String, resetting: Bool, until: Int64) {
            self.site = site; self.section = section; self.resetting = resetting; self.until = until
        }
        public var siteName: String { site == "INSTAGRAM" ? "Instagram" : "YouTube" }
    }
    public var intervention: Intervention?

    /// Decodes a snapshot, or nil for any other message / protocol version.
    public static func decode(_ data: Data) -> IslandSnapshot? {
        guard let snapshot = try? JSONDecoder().decode(IslandSnapshot.self, from: data),
              snapshot.v == Bridge.protocolVersion, snapshot.type == "SNAPSHOT" else { return nil }
        return snapshot
    }
}

/// Any extension → island message.
public enum IslandMessage: Equatable, Sendable {
    case snapshot(IslandSnapshot)
    case stats(IslandStats)
    case requestMacActivity
    case combinedStats(CombinedStats?)
    case aiRequest(AiRequest)
    case workspace(ChromeWorkspaceMessage)

    public static func decode(_ data: Data) -> IslandMessage? {
        if let s = IslandSnapshot.decode(data) { return .snapshot(s) }
        if let workspace = ChromeWorkspaceMessage.decode(data) { return .workspace(workspace) }
        if let r = AiRequest.decode(data) { return .aiRequest(r) }
        if let s = IslandStats.decode(data) { return .stats(s) }
        if let sync = try? JSONDecoder().decode(SyncBridgeEnvelope.self, from: data), sync.v == Bridge.protocolVersion {
            if sync.type == "REQUEST_MAC_ACTIVITY" { return .requestMacActivity }
            if sync.type == "SYNC_STATS" { return .combinedStats(sync.summary) }
        }
        return nil
    }
}

/// Island → extension. The extension decides what is allowed (e.g. Strict End opens the popup).
public enum IslandCommand: String, Sendable, CaseIterable {
    case end = "END", extend = "EXTEND"
    case quickStart = "QUICK_START", openPopup = "OPEN_POPUP", getSnapshot = "GET_SNAPSHOT"
    /// Turns the Reels/Shorts counter on. There is deliberately no "off" command: that stays in the popup.
    case enableTracking = "ENABLE_TRACKING"
    /// Answer the pending messaging check-in, like its in-page buttons: Work adds ten minutes, Return leaves DMs.
    case dmWork = "DM_WORK", dmReturn = "DM_RETURN"
    /// End a session a schedule just started (Android's "Skip / End" notification action).
    case skipScheduled = "SKIP_SCHEDULED"
    /// Ask for `IslandStats` (the Statistics + Insights window).
    case getStats = "GET_STATS"

    public var json: Data {
        // Fixed keys and enum values: no escaping needed.
        Data(#"{"v":\#(Bridge.protocolVersion),"type":"COMMAND","command":"\#(rawValue)"}"#.utf8)
    }

    public func json(sessionID: String?) -> Data {
        guard let sessionID, [.end, .extend, .skipScheduled].contains(self) else { return json }
        return (try? JSONSerialization.data(withJSONObject: ["v": Bridge.protocolVersion, "type": "COMMAND",
                "command": rawValue, "sessionId": sessionID])) ?? json
    }
}

/// Chrome Native Messaging framing: a 32-bit length in native byte order (little-endian on Apple
/// silicon and Intel), then that many bytes of UTF-8 JSON. The app socket reuses the same framing,
/// so the host can relay whole messages without understanding them.
public enum Frame {
    /// Chrome refuses messages from a host larger than 1 MB.
    public static let maxSize = 1 << 20

    public static func encode(_ payload: Data) -> Data {
        var length = UInt32(payload.count).littleEndian
        var out = Data(bytes: &length, count: 4)
        out.append(payload)
        return out
    }
}

/// Collects bytes from a stream and returns each complete frame.
public struct FrameReader: Sendable {
    public enum Failure: Error, Equatable { case tooLarge(Int) }
    private var buffer = Data()

    public init() {}

    public mutating func append(_ bytes: Data) throws -> [Data] {
        buffer.append(bytes)
        var frames: [Data] = []
        while buffer.count >= 4 {
            let length = buffer.prefix(4).withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
            guard length <= Frame.maxSize else { throw Failure.tooLarge(length) }
            guard buffer.count >= 4 + length else { break }
            frames.append(Data(buffer.dropFirst(4).prefix(length)))
            buffer = Data(buffer.dropFirst(4 + length))
        }
        return frames
    }
}

/// Extension → island: run one prompt on the Mac's on-device model (Apple Foundation Models) when
/// Chrome has no built-in model. Answered with `AI_RESULT` carrying the same `id` and the text, or
/// `null` when the Mac can't answer. Nothing is stored or logged; the Mac model stays on the Mac.
public struct AiRequest: Decodable, Equatable, Sendable {
    public static let maxPromptLength = 2_000
    public var v: Int
    public var type: String
    public var id: String
    public var system: String
    public var user: String

    public static func decode(_ data: Data) -> AiRequest? {
        guard let r = try? JSONDecoder().decode(AiRequest.self, from: data), r.v == Bridge.protocolVersion,
              r.type == "AI_REQUEST", !r.id.isEmpty, r.id.count <= 64,
              r.system.count <= maxPromptLength, r.user.count <= maxPromptLength, !r.user.isEmpty else { return nil }
        return r
    }

    /// The reply frame for this request.
    public func result(_ text: String?) -> Data {
        let message: [String: Any] = ["v": Bridge.protocolVersion, "type": "AI_RESULT", "id": id, "text": text ?? NSNull()]
        return (try? JSONSerialization.data(withJSONObject: message)) ?? Data()
    }
}
