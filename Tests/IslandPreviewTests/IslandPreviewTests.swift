import Foundation
import Testing
@testable import WaitaSecondIsland

@MainActor
@Test func previewTransportAndMixer() throws {
    let model = IslandModel()
    IslandPreview.prepare(model)
    let first = try #require(model.nowPlaying)
    model.actions.media(.toggle)
    #expect(model.nowPlaying?.playing == false)
    model.actions.media(.seek(42))
    #expect(model.nowPlaying?.position == 42)
    model.actions.media(.next)
    #expect(model.nowPlaying?.trackID != first.trackID)
    model.actions.media(.previous)
    #expect(model.nowPlaying?.trackID == first.trackID)
    model.actions.toggleMute()
    #expect(model.muted)
    model.actions.setVolume(0.3)
    #expect(model.volume == 0.3 && !model.muted)
    #expect(!model.connected)
}

@MainActor
@Test func compactPlaybackOpensIntoTheSameDashboardOnEitherDisplay() {
    for notchWidth: CGFloat in [0, 185] {
        let model = IslandModel()
        IslandPreview.prepare(model)
        model.notchWidth = notchWidth
        let compact = model.pillWidth
        #expect(compact > notchWidth)
        #expect(!model.needsClock)
        model.beginHover()
        #expect(model.pillWidth > compact)
        #expect(model.rows(at: Date()) == [.media, .utilities, .tabs])
        #expect(model.needsClock)
        model.tab = .shelf
        #expect(model.rows(at: Date()) == [.shelf, .tabs])
        #expect(!model.needsClock)
    }
}
