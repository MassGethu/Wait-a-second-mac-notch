import Foundation

public struct CombinedStats: Decodable, Equatable, Sendable {
    public struct App: Decodable, Equatable, Sendable {
        public let name: String
        public let ms: Int64
        public let opens: Int
    }

    public struct Device: Decodable, Equatable, Sendable {
        public let source: String
        public let dates: [String]
        public let attempts: Int
        public let redirects: Int
        public let reels: Int
        public let shorts: Int
        public let permissionMissing: Bool
        public let screenMs: Int64?
        public let apps: [App]
    }

    public let focusMs: Int64
    public let attempts: Int
    public let redirects: Int
    public let reels: Int
    public let shorts: Int
    public let devices: [Device]
}

struct SyncBridgeEnvelope: Decodable {
    let v: Int
    let type: String
    let summary: CombinedStats?
}
