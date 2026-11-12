import Foundation

/// The message contract with the Chrome extension (`src/shared/islandBridge.ts` there).
/// Keep the two in step; bump `protocolVersion` on both sides for breaking changes.
public enum Bridge {
    public static let protocolVersion = 1
    public static let hostName = "com.waitasecond.island"

    /// `~/Library/Application Support/WaitaSecondIsland/island.sock`: the app listens, the host connects.
    public static func socketURL(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appending(path: "Library/Application Support/WaitaSecondIsland/island.sock")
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

    /// Decodes a snapshot, or nil for any other message / protocol version.
    public static func decode(_ data: Data) -> IslandSnapshot? {
        guard let snapshot = try? JSONDecoder().decode(IslandSnapshot.self, from: data),
              snapshot.v == Bridge.protocolVersion, snapshot.type == "SNAPSHOT" else { return nil }
        return snapshot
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

    public var json: Data {
        // Fixed keys and enum values: no escaping needed.
        Data(#"{"v":\#(Bridge.protocolVersion),"type":"COMMAND","command":"\#(rawValue)"}"#.utf8)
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
