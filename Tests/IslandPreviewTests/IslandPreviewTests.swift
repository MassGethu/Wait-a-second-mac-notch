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
        #expect(IslandModel.Tab.allCases.first == .focus)
        #expect(model.tab == .home)
        model.beginHover()
        #expect(model.pillWidth > compact)
        #expect(model.rows(at: Date()) == [.media, .utilities])
        #expect(model.needsClock)
        model.menuOpen = true
        #expect(model.rows(at: Date()) == [.navigation])
        model.tab = .shelf
        #expect(model.rows(at: Date()) == [.shelf])
        #expect(!model.needsClock)
    }
}

@MainActor
@Test func idleIslandFitsCameraAndOfflineTimerEndsCleanly() {
    let model = IslandModel()
    model.notchWidth = 185
    #expect(model.pillWidth == 185)
    #expect(model.wingWidth == 0)
    model.startLocalTimer(topic: "Read chapter three", minutes: 10)
    #expect(model.visibleSession?.topic == "Read chapter three")
    #expect(model.needsClock)
    model.endLocalTimer()
    #expect(model.visibleSession == nil)
    #expect(model.pillWidth == 185)
}

@MainActor
@Test func overlappingAgentSessionsEndIndependently() {
    let state = AgentActivity()
    var completions: [String] = []
    state.finished = { completions.append($0) }
    state.receive(name: "Codex", id: "first", action: "start")
    state.receive(name: "Claude", id: "second", action: "start")
    state.receive(name: "Claude", id: "second", action: "stop")
    #expect(state.latest?.name == "Codex")
    state.receive(name: "Claude", id: "second", action: "stop")
    #expect(completions == ["Claude"])
    state.receive(name: "Codex", id: "first", action: "cancel")
    #expect(state.latest == nil)
}
