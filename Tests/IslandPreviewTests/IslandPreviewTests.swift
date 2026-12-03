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
@Test func homeFitsStudyBesidePlaybackAndKeepsLyricsReachable() {
    let model = IslandModel()
    IslandPreview.prepare(model)
    let now = Date()
    let view = IslandView(model: model)
    #expect(view.showsCompactLyrics(at: now))
    model.hovered = true
    #expect(model.homeShowsStudyColumn(at: now))
    #expect(model.homeHasDetailedLayout(at: now))
    #expect(model.pillWidth(at: now) == 920)
    #expect(model.pillOffset(at: now) == 78)
    #expect(model.surfaceHeight(at: now) == model.pillHeight + 226)
    #expect(!view.showsCompactLyrics(at: now))

    model.musicLyrics.isVisible = true
    let expandedRows = model.rows(at: now)
    #expect(Array(expandedRows.prefix(3)) == [.media, .utilities, .lyrics])
    #expect(model.visibleRowsHeight(at: now) >= expandedRows.prefix(3).reduce(0) { $0 + model.height(for: $1, at: now) })
    let expandedHeight = model.surfaceHeight(at: now)
    model.maximumPillWidth = 330
    #expect(!model.homeShowsStudyColumn(at: now))
    #expect(!model.homeHasDetailedLayout(at: now))
    #expect(model.rows(at: now) == expandedRows)
    #expect(model.surfaceHeight(at: now) <= expandedHeight)
    #expect(model.pillOffset(at: now) == 0)

    model.hovered = false
    model.maximumPillWidth = model.notchWidth + 50
    #expect(!view.showsCompactLyrics(at: now))
}

@MainActor
@Test func reopeningIslandDoesNotReopenShelfFromPreviousVisit() {
    let model = IslandModel()
    model.tab = .shelf
    model.beginHover()
    #expect(model.tab == .home)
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

@MainActor
@Test func presentationRestoresActivityAndKeepsInteractivePanelOpenDuringHUD() {
    let model = IslandModel()
    let now = Date()
    #expect(model.presentation(at: now) == .idle)

    model.startLocalTimer(topic: "Read", minutes: 10)
    #expect(model.presentation(at: now) == .compact)
    model.flash(.volume(0.52, muted: false))
    #expect(model.presentation(at: now) == .transient(.hud(.volume(0.52, muted: false))))
    model.hovered = true
    model.tab = .clipboard
    #expect(model.presentation(at: now) == .special(.clipboard))
    #expect(model.rows(at: now) == [.clipboard])
    model.tab = .shelf
    #expect(model.presentation(at: now) == .panel(.shelf))

    model.compactOnly = true
    #expect(model.presentation(at: now) == .compact)
    #expect(!model.allowsInterruptions)
    #expect(model.rows(at: now).isEmpty)
    #expect(model.presentedHUD(at: now) == nil)
    #expect(model.visibleSession?.topic == "Read")
    model.endLocalTimer()
}

@MainActor
@Test func expandedIslandRespectsAvailableDisplayBounds() {
    let model = IslandModel()
    model.notchWidth = 185
    model.maximumPillWidth = 310
    model.maximumPillHeight = 130
    model.hovered = true
    model.tab = .study
    let now = Date()
    #expect(model.pillWidth(at: now) == 310)
    #expect(model.rowsHeight(at: now) > model.visibleRowsHeight(at: now))
    #expect(model.surfaceHeight(at: now) == 130)
}
