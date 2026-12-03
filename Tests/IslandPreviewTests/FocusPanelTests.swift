import Foundation
import IslandCore
import Testing
@testable import WaitaSecondIsland

@Test func focusDraftValidatesAndUsesExistingChromeCommand() throws {
    let draft = FocusDraft(topic: "  Study proofs\n", minutes: 25, mode: .strict)
    let data = try #require(draft.browserCommand)
    let command = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(command["topic"] as? String == "Study proofs")
    #expect(command["command"] as? String == "START_SESSION")
    #expect(command["mode"] as? String == "STRICT")
    #expect(command["minutes"] as? Int == 25)
    for (topic, minutes) in [(" ", 25), (String(repeating: "a", count: 121), 25), ("Read", 0), ("Read", 481)] {
        #expect(FocusDraft(topic: topic, minutes: minutes, mode: .light).browserCommand == nil)
    }
}

@MainActor
@Test func focusStartKeepsMacTimerLocalAndDoesNotReplaceRunningTimer() {
    let model = IslandModel()
    var requestedBrowser = false
    model.requestBrowserFocus = { _ in requestedBrowser = true }
    model.startFocus(.init(topic: "Read", minutes: 15, mode: .strict))
    #expect(model.localTimer?.topic == "Read")
    #expect(model.localTimer?.mode == .light)
    model.startFocus(.init(topic: "A different goal", minutes: 50, mode: .light))
    #expect(model.localTimer?.topic == "Read")
    #expect(!requestedBrowser)
    model.endLocalTimer()
    #expect(model.visibleSession == nil)
}

@MainActor
@Test func browserFocusWaitsForConfirmationAndHandlesDisconnect() throws {
    let model = IslandModel()
    model.connected = true
    var requests = 0
    model.requestBrowserFocus = { _ in requests += 1 }
    let draft = FocusDraft(topic: "Review", minutes: 25, mode: .strict)
    model.startFocus(draft)
    model.startFocus(draft)
    #expect(requests == 1)
    #expect(model.focusRequestPending)
    #expect(model.visibleSession == nil)
    let snapshot = try #require(IslandSnapshot.decode(Data("""
        {"v":1,"type":"SNAPSHOT","sentAt":1000,
        "session":{"topic":"Review","mode":"STRICT","startTimestamp":1000,"plannedDurationMinutes":25,"accumulatedPausedTime":0}}
        """.utf8)))
    model.apply(snapshot)
    #expect(!model.focusRequestPending)
    #expect(model.visibleSession?.mode == .strict)
    model.connected = false
    model.startFocus(.init(topic: "Mac-only", minutes: 15, mode: .light))
    #expect(model.localTimer?.topic == "Mac-only")
    model.endLocalTimer()
    model.connected = true
    model.startFocus(draft)
    model.connected = false
    #expect(!model.focusRequestPending)
    #expect(model.focusRequestMessage != nil)
}

@MainActor
@Test func focusPanelUsesShallowRowsOnWideAndNarrowDisplays() {
    let model = IslandModel()
    model.hovered = true
    model.tab = .focus
    let now = Date()
    #expect(model.rows(at: now) == [.focus])
    #expect(model.pillWidth(at: now) == 760)
    #expect(model.visibleRowsHeight(at: now) == 190)
    model.maximumPillWidth = 330
    #expect(model.pillWidth(at: now) == 330)
    #expect(model.pillOffset(at: now) == 0)
    #expect(model.visibleRowsHeight(at: now) == 226)
}
