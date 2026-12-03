import Foundation
import IslandCore

/// App-owned local file. A browser close acknowledgment is sent only after replace succeeds.
@MainActor @Observable
final class WorkspaceStore {
    static let defaultURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/WaitaSecondIsland/workspaces/workspaces.json")
    private(set) var items: [ChromeWorkspace] = []
    private(set) var error: String?
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private var archiveCanWrite = true
    private let url: URL
    private static let fileLimit = 24_000_000
    private static let savedLimit = 40
    private static let recoveryLimit = 3

    init(url: URL = WorkspaceStore.defaultURL) {
        self.url = url
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: Self.fileLimit + 1) ?? Data()
            guard data.count <= Self.fileLimit else { throw CocoaError(.fileReadCorruptFile) }
            let decoded = try JSONDecoder().decode([ChromeWorkspace].self, from: data)
            var identifiers = Set<UUID>()
            guard decoded.allSatisfy({ $0.isValid && identifiers.insert($0.id).inserted }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            items = decoded
        } catch CocoaError.fileNoSuchFile {
        } catch {
            self.error = "Saved workspaces could not be read."
            archiveCanWrite = false
        }
    }

    @discardableResult
    func capture(_ workspace: ChromeWorkspace) -> Bool {
        guard !items.contains(where: { $0.id == workspace.id }) else { return false }
        let recovery = items.filter { $0.source == .recovery }
        let saved = items.filter { $0.source == .saved }
        if workspace.source == .recovery {
            if recovery.first?.windows == workspace.windows { return true }
            return commit([workspace] + Array(recovery.prefix(Self.recoveryLimit - 1)) + saved)
        }
        guard saved.count < Self.savedLimit else {
            error = "Remove a saved workspace before adding another."
            return false
        }
        return commit([workspace] + items)
    }

    @discardableResult
    func edit(_ workspace: ChromeWorkspace) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == workspace.id }) else { return false }
        if items[index].source != workspace.source && items.count(where: { $0.source == .saved }) >= Self.savedLimit {
            error = "Remove a saved workspace before keeping another."
            return false
        }
        var updated = items
        updated[index] = workspace
        return commit(updated)
    }

    @discardableResult
    func remove(_ id: UUID) -> Bool {
        commit(items.filter { $0.id != id })
    }

    private func commit(_ updated: [ChromeWorkspace]) -> Bool {
        guard archiveCanWrite else { return false }
        do {
            guard updated.allSatisfy(\.isValid) else { throw CocoaError(.fileWriteInvalidFileName) }
            let data = try JSONEncoder().encode(updated)
            guard data.count <= Self.fileLimit else { throw CocoaError(.fileWriteOutOfSpace) }
            let files = FileManager.default
            let folder = url.deletingLastPathComponent()
            try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            let temporary = folder.appending(path: UUID().uuidString)
            defer { try? files.removeItem(at: temporary) }
            guard files.createFile(atPath: temporary.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let handle = try FileHandle(forWritingTo: temporary)
            defer { try? handle.close() }
            try handle.write(contentsOf: data)
            try handle.synchronize()
            guard rename(temporary.path, url.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
            items = updated
            error = nil
            changed()
            return true
        } catch {
            self.error = "Saved workspaces could not be written."
            return false
        }
    }
}
