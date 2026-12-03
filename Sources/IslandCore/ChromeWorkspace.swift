import Foundation

public struct ChromeWorkspace: Codable, Equatable, Identifiable, Sendable {
    public struct Window: Codable, Equatable, Sendable {
        public struct Tab: Codable, Equatable, Sendable {
            public let url: URL
            public let title: String
            public let pinned: Bool
            public let active: Bool
            public let groupID: Int?
        }

        public struct Group: Codable, Equatable, Sendable {
            public let id: Int
            public let title: String
            public let color: String
            public let collapsed: Bool
        }

        public let tabs: [Tab]
        public let groups: [Group]
    }

    public enum Source: String, Codable, Sendable { case saved, recovery }

    public let id: UUID
    public var name: String
    public var notes: String
    public var reminder: Date?
    public var studyTaskID: String?
    public var studyScope: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var source: Source
    public let windows: [Window]

    public init(id: UUID = UUID(), name: String, createdAt: Date, source: Source, windows: [Window]) {
        self.id = id
        self.name = name
        self.notes = ""
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.source = source
        self.windows = windows
    }

    public var tabCount: Int { windows.reduce(0) { $0 + $1.tabs.count } }
    public var isValid: Bool {
        !name.isEmpty && name.utf8.count <= 256 && notes.utf8.count <= 2_000 && Self.valid(windows)
    }

    public static func valid(_ windows: [Window]) -> Bool {
        guard (1...16).contains(windows.count), windows.reduce(0, { $0 + $1.tabs.count }) <= 120 else { return false }
        return windows.allSatisfy { window in
            let ids = Set(window.groups.map(\.id))
            return !window.tabs.isEmpty && ids.count == window.groups.count && ids.count <= window.tabs.count &&
                window.groups.allSatisfy { $0.id >= 0 && $0.title.utf8.count <= 200 && colors.contains($0.color) } &&
                window.tabs.count(where: \.active) <= 1 &&
                window.tabs.allSatisfy { tab in
                    let url = tab.url
                    return tab.title.utf8.count <= 400 && url.absoluteString.utf8.count <= 4_096 &&
                        ["https", "http"].contains(url.scheme?.lowercased() ?? "") &&
                        url.host?.isEmpty == false && url.user == nil && url.password == nil &&
                        (tab.groupID.map { ids.contains($0) && !tab.pinned } ?? true)
                }
        }
    }

    private static let colors: Set<String> = ["grey", "blue", "red", "yellow", "green", "pink", "purple", "cyan", "orange"]
}

public enum WorkspaceCaptureScope: String, CaseIterable, Identifiable, Sendable {
    case window, selected, group
    public var id: Self { self }
    public var title: String {
        switch self {
        case .window: "Current Window"
        case .selected: "Selected Tabs"
        case .group: "Current Tab Group"
        }
    }
}

public struct ChromeWorkspaceMessage: Decodable, Equatable, Sendable {
    public enum Action: String, Decodable, Sendable { case ready, permission, capture, recovery, closed, restored, changed, error }

    public let action: Action
    public let id: UUID?
    public let windows: [ChromeWorkspace.Window]?
    public let skipped: Int?
    private let v: Int
    private let type: String

    public static func decode(_ data: Data) -> Self? {
        guard let message = try? JSONDecoder().decode(Self.self, from: data),
              message.v == Bridge.protocolVersion, message.type == "WORKSPACE",
              (0...10_000).contains(message.skipped ?? 0) else { return nil }
        switch message.action {
        case .capture, .recovery:
            guard (message.action == .recovery || message.id != nil),
                  let windows = message.windows, ChromeWorkspace.valid(windows) else { return nil }
        case .closed, .restored, .changed, .error:
            guard message.id != nil else { return nil }
        case .ready, .permission:
            break
        }
        return message
    }
}
