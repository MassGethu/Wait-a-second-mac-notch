import Foundation
import Testing
@testable import WaitaSecondIsland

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
