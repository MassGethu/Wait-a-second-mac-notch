import Foundation
import Testing
@testable import WaitaSecondIsland

@Test func lyricImportDecodesTextAndBoundsReads() throws {
    let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: scratch) }
    let file = scratch.appendingPathComponent("fixture.lrc")

    let encodedText = try #require("[00:03.200] Original fixture".data(using: .utf16))
    try encodedText.write(to: file)
    let document = try MusicLyrics.readFile(file)
    #expect(document.isTimed)
    #expect(document.lines.first?.text == "Original fixture")
    #expect(document.activeLine(at: 3.2) == 0)

    try Data(repeating: 65, count: 256 * 1024 + 1).write(to: file)
    #expect(throws: (any Error).self) { try MusicLyrics.readFile(file) }
    try Data([0x00, 0xAF, 0x00]).write(to: file)
    #expect(throws: (any Error).self) { try MusicLyrics.readFile(file) }
}

@MainActor @Test func lyricDisclosurePreservesPlaybackAndFitsCoreRows() throws {
    let model = IslandModel()
    IslandPreview.prepare(model)
    let track = try #require(model.nowPlaying)
    let now = Date()
    model.beginHover()
    #expect(model.rows(at: now) == [.media, .utilities])

    model.musicLyrics.isVisible = true
    #expect(model.rows(at: now) == [.media, .utilities, .lyrics])
    #expect(model.surfaceHeight(at: now) <= model.maximumPillHeight)
    #expect(model.nowPlaying == track)

    model.musicLyrics.isVisible = false
    #expect(model.rows(at: now) == [.media, .utilities])
    #expect(model.nowPlaying == track)
}

@MainActor @Test func lyricTrackIdentitySeparatesSourcesAndSystemAlbums() throws {
    let model = IslandModel()
    IslandPreview.prepare(model)
    var playing = try #require(model.nowPlaying)
    let first = playing.key
    playing.album = "Different recording"
    #expect(playing.key != first)

    playing.source = .music
    let music = playing.key
    playing.position = 40
    playing.playing = false
    #expect(playing.key == music)
    playing.source = .spotify
    #expect(playing.key != music)
}

@MainActor @Test func musicReplyDistinguishesSavedLyricsFromPermissionAndTrackChanges() {
    let music = "A10"
    #expect(MusicLyrics.musicResult("denied", expectedTrackID: music) == .permissionDenied)
    #expect(MusicLyrics.musicResult("A10\n", expectedTrackID: music) == .unavailable)
    #expect(MusicLyrics.musicResult("B20\nA fixture", expectedTrackID: music) == .trackChanged)
    if case .lyrics(let document) = MusicLyrics.musicResult("A10\nFirst line\nSecond line", expectedTrackID: music) {
        #expect(document.lines.map(\.text) == ["First line", "Second line"])
    } else { Issue.record("Music’s saved lyrics should be decoded") }
}
