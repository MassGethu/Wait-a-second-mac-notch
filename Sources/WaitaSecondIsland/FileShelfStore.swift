import AppKit
import Observation

/// The shelf holds references to original files. Only pins are saved between launches.
@MainActor @Observable
final class FileShelfStore {
    private(set) var urls: [URL] = []
    private(set) var message: String?
    private var pins: [Pin] = []
    var targeted = false
    var isDragging = false
    @ObservationIgnored let thumbnails = NSCache<NSURL, NSImage>()
    private let storageURL: URL

    private struct Pin: Codable, Equatable {
        var url: URL
        var bookmark: Data?

        func resolved() -> Pin {
            var stale = false
            guard let bookmark,
                  let resolved = try? URL(resolvingBookmarkData: bookmark,
                                          options: [.withoutUI, .withoutMounting, .withoutImplicitStartAccessing],
                                          relativeTo: nil, bookmarkDataIsStale: &stale), resolved.isFileURL else { return self }
            let file = resolved.standardizedFileURL
            let refreshed = stale ? (try? file.bookmarkData(options: .withoutImplicitSecurityScope)) : nil
            return Pin(url: file, bookmark: refreshed ?? bookmark)
        }
    }

    init(storageURL: URL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/WaitaSecondIsland/shelf/pins.json")) {
        self.storageURL = storageURL
        thumbnails.countLimit = 64
        do {
            let stored = try JSONDecoder().decode([Pin].self, from: Data(contentsOf: storageURL))
            var seen = Set<String>()
            pins = stored.filter { $0.url.isFileURL }.map { $0.resolved() }
                .filter { seen.insert($0.url.path).inserted }
            urls = pins.map(\.url)
            // A refreshed bookmark follows a moved file even if its previous volume is later unavailable.
            if pins != stored { _ = persist(pins) }
        } catch CocoaError.fileReadNoSuchFile {
            // A fresh shelf has no pins file yet.
        } catch {
            message = "Saved pins couldn’t be loaded."
        }
    }

    @discardableResult
    func add(_ incoming: [URL]) -> Int {
        var seen = Set(urls.map(\.path))
        let additions = incoming.compactMap { url -> URL? in
            guard url.isFileURL else { return nil }
            let file = url.standardizedFileURL
            return seen.insert(file.path).inserted ? file : nil
        }
        urls.append(contentsOf: additions)
        return additions.count
    }

    func isPinned(_ url: URL) -> Bool { pins.contains { $0.url == url } }

    func togglePin(_ url: URL) {
        guard urls.contains(url) else { return }
        var updated = pins
        if let index = updated.firstIndex(where: { $0.url == url }) {
            updated.remove(at: index)
        } else {
            guard isAvailable(url) else { return }
            let bookmark = try? url.bookmarkData(options: .withoutImplicitSecurityScope)
            updated.append(Pin(url: url, bookmark: bookmark))
        }
        if persist(updated) { pins = updated }
    }

    func remove(_ url: URL) {
        if isPinned(url) {
            let remaining = pins.filter { $0.url != url }
            guard persist(remaining) else { return }
            pins = remaining
        }
        urls.removeAll { $0 == url }
        thumbnails.removeObject(forKey: url as NSURL)
        message = nil
    }

    func clear(keepingPinned: Bool) {
        if !keepingPinned && !pins.isEmpty {
            guard persist([]) else { return }
            pins.removeAll()
        }
        let kept = Set(pins.map(\.url))
        urls.removeAll { !kept.contains($0) }
        thumbnails.removeAllObjects()
        message = nil
    }

    private func persist(_ updated: [Pin]) -> Bool {
        do {
            let directory = storageURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                     attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(updated).write(to: storageURL, options: .atomic)
            message = nil
            return true
        } catch {
            message = "Changes to saved pins couldn’t be written."
            return false
        }
    }

    func open(_ url: URL) {
        guard isAvailable(url) else { return }
        if !NSWorkspace.shared.open(url) { message = "This item couldn’t be opened." }
    }

    func reveal(_ url: URL) {
        guard isAvailable(url) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func draggingItem(for url: URL) -> NSDraggingItem? {
        guard url.isFileURL, isAvailable(url) else { return nil }
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(NSRect(x: 0, y: 0, width: 48, height: 48),
                              contents: NSWorkspace.shared.icon(forFile: url.path))
        return item
    }

    func dragProvider(for url: URL) -> NSItemProvider {
        isAvailable(url) ? NSItemProvider(object: url as NSURL) : NSItemProvider()
    }

    private func isAvailable(_ url: URL) -> Bool {
        let available = (try? url.checkResourceIsReachable()) == true
        message = available ? nil : "The original item is unavailable."
        return available
    }

    func acceptDrop(_ urls: [URL], providerCount: Int) {
        add(urls)
        let received = urls.count(where: \.isFileURL)
        if received == 0 {
            message = "The drop didn’t contain any available file references."
        } else {
            message = received < providerCount ? "Some file references couldn’t be added." : nil
        }
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.prompt = "Add to Shelf"
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.begin { [weak self] result in
            if result == .OK {
                self?.add(panel.urls)
                self?.message = nil
            }
        }
    }
}

struct ShelfFileMetadata {
    let kind: String
    let bytes: Int?
    let modified: Date?
    let isDirectory: Bool

    init?(url: URL) {
        guard (try? url.checkResourceIsReachable()) == true,
              let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey,
                                                            .isDirectoryKey]) else { return nil }
        isDirectory = values.isDirectory == true
        // Launch Services may not be able to name a kind even when the file itself is accessible.
        let kindName = try? url.resourceValues(forKeys: [.localizedTypeDescriptionKey]).localizedTypeDescription
        let fallback = url.pathExtension.isEmpty ? "File" : "\(url.pathExtension.uppercased()) file"
        kind = kindName ?? (isDirectory ? "Folder" : fallback)
        bytes = isDirectory ? nil : values.fileSize
        modified = values.contentModificationDate
    }
}
