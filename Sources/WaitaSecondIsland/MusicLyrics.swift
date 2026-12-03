import AppKit
import IslandCore
import Observation
import UniformTypeIdentifiers

@MainActor @Observable
final class MusicLyrics {
    enum Source {
        case musicLibrary, importedFile, lrclib

        var title: String {
            switch self {
            case .musicLibrary: "Music library"
            case .importedFile: "Imported file"
            case .lrclib: "LRCLIB"
            }
        }
    }

    struct Entry {
        let document: LyricDocument
        let source: Source
    }

    var isVisible = false
    private var entries: [NowPlaying.TrackKey: Entry] = [:]
    private var recentTracks: [NowPlaying.TrackKey] = []
    private var importTrack: NowPlaying.TrackKey?
    private var importError: (track: NowPlaying.TrackKey, message: String)?
    private var musicStatus: (track: NowPlaying.TrackKey, result: MusicResult)?

    enum MusicResult: Equatable {
        case lyrics(LyricDocument), unavailable, permissionDenied, trackChanged
    }

    private static let maximumTracks = 16
    private nonisolated static let maximumFileSize = 256 * 1024

    func entry(for track: NowPlaying.TrackKey) -> Entry? { entries[track] }
    func isImporting(_ track: NowPlaying.TrackKey) -> Bool { importTrack == track }
    func status(for track: NowPlaying.TrackKey) -> MusicResult? {
        musicStatus?.track == track ? musicStatus?.result : nil
    }

    func error(for track: NowPlaying.TrackKey) -> String? {
        importError?.track == track ? importError?.message : nil
    }

    func fetchFromMusic(for track: NowPlaying) async {
        guard track.source == .music, !track.trackID.isEmpty, entries[track.key] == nil,
              !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty else { return }
        let reply = await withCheckedContinuation { continuation in
            ScriptRunner.shared.run(Self.musicScript) { continuation.resume(returning: $0) }
        }
        guard !Task.isCancelled, entries[track.key] == nil else { return }
        let result = Self.musicResult(reply, expectedTrackID: track.trackID)
        musicStatus = (track.key, result)
        if case .lyrics(let document) = result {
            save(document, for: track.key, source: .musicLibrary)
        }
    }

    func fetchSyncedLyrics(for track: NowPlaying) async -> String? {
        guard entries[track.key] == nil else { return nil }
        let result = await LRCLIBLyrics.lookup(track)
        guard !Task.isCancelled, entries[track.key] == nil else { return nil }
        switch result {
        case .match(let document):
            save(document, for: track.key, source: .lrclib)
            return nil
        case .noMatch:
            return "LRCLIB has no matching synced lyrics for this recording."
        case .failed:
            return "Couldn’t load lyrics from LRCLIB. Try again."
        }
    }

    static let musicScript = """
        try
            if application "Music" is not running then return "changed"
            tell application "Music"
                if player state is stopped then return "changed"
                set playingTrack to current track
                set trackID to persistent ID of playingTrack
                set lyricText to ""
                try
                    set lyricText to lyrics of playingTrack
                end try
                if lyricText is missing value or lyricText is "" then
                    try
                        set libraryTrack to first file track of library playlist 1 whose persistent ID is trackID
                        set lyricText to lyrics of libraryTrack
                    end try
                end if
                if lyricText is missing value then set lyricText to ""
                return trackID & linefeed & lyricText
            end tell
        on error number errorNumber
            if errorNumber is -1743 then return "denied"
            return "unavailable"
        end try
        """

    static func musicResult(_ reply: String?, expectedTrackID: String) -> MusicResult {
        guard let reply else { return .unavailable }
        if reply == "denied" { return .permissionDenied }
        if reply == "changed" { return .trackChanged }
        guard reply.utf8.count <= maximumFileSize, let separator = reply.firstIndex(of: "\n") else { return .unavailable }
        guard reply[..<separator] == expectedTrackID else { return .trackChanged }
        guard let document = LyricDocument(text: String(reply[reply.index(after: separator)...])) else { return .unavailable }
        return .lyrics(document)
    }

    func chooseFile(for track: NowPlaying.TrackKey) {
        guard importTrack == nil else { return }
        importTrack = track
        importError = nil
        let panel = NSOpenPanel()
        panel.title = "Import Lyrics"
        panel.prompt = "Import"
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.plainText]
        if let lrc = UTType(filenameExtension: "lrc", conformingTo: .plainText) { panel.allowedContentTypes.append(lrc) }
        panel.begin { [weak self] response in
            guard let self else { return }
            guard response == .OK, let url = panel.url else {
                self.importTrack = nil
                return
            }
            Task { await self.importFile(url, for: track) }
        }
    }

    private func importFile(_ url: URL, for track: NowPlaying.TrackKey) async {
        defer { importTrack = nil }
        do {
            let document = try await Task.detached(priority: .userInitiated) { try Self.readFile(url) }.value
            save(document, for: track, source: .importedFile)
        } catch {
            importError = (track, (error as? FileError)?.message ?? "The lyrics file could not be opened.")
        }
    }

    private func save(_ document: LyricDocument, for track: NowPlaying.TrackKey, source: Source) {
        entries[track] = Entry(document: document, source: source)
        recentTracks.removeAll { $0 == track }
        recentTracks.append(track)
        if recentTracks.count > Self.maximumTracks { entries.removeValue(forKey: recentTracks.removeFirst()) }
    }

    private enum FileError: Error {
        case tooLarge, invalidText

        var message: String {
            switch self {
            case .tooLarge: "Choose a lyrics file under 256 KB."
            case .invalidText: "Choose a nonempty UTF-8 or UTF-16 lyrics file."
            }
        }
    }

    nonisolated static func readFile(_ url: URL) throws -> LyricDocument {
        let hasScope = url.startAccessingSecurityScopedResource()
        defer { if hasScope { url.stopAccessingSecurityScopedResource() } }
        guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { throw FileError.invalidText }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: maximumFileSize + 1) ?? Data()
        guard data.count <= maximumFileSize else { throw FileError.tooLarge }
        let text: String?
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            text = String(data: data, encoding: .utf16)
        } else {
            let bytes = data.starts(with: [0xEF, 0xBB, 0xBF]) ? Data(data.dropFirst(3)) : data
            text = String(data: bytes, encoding: .utf8)
        }
        guard let text, !text.contains("\0"), let document = LyricDocument(text: text) else { throw FileError.invalidText }
        return document
    }
}
