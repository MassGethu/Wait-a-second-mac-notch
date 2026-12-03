import Foundation
import IslandCore
import Testing
@testable import WaitaSecondIsland

@MainActor @Test func hydrationNoticeIsCenteredUnderThePhysicalNotch() {
    let screen = CGRect(x: 1_470, y: 30, width: 1_320, height: 860)
    let geometry = NotchGeometry(frame: screen, safeAreaTop: 34,
                                 leftArea: CGRect(x: 1_470, y: 856, width: 510, height: 34),
                                 rightArea: CGRect(x: 2_150, y: 856, width: 640, height: 34))
    let notice = HydrationOverlayController.noticeFrame(geometry: geometry, screenFrame: screen)
    #expect(notice.midX == geometry.notch.midX)
    #expect(notice.midX != screen.midX)
    #expect(notice.maxY == geometry.notch.minY - 3)
    #expect(screen.contains(notice))
}

@MainActor @Test func hydrationAllowsFocusAndOpenPanelButDefersInFullscreen() {
    let model = IslandModel()
    #expect(model.canShowHydration)
    model.hovered = true
    model.keyboardOpen = true
    #expect(model.canShowHydration)
    model.startLocalTimer(topic: "Practice", minutes: 25)
    #expect(model.canShowHydration)
    model.endLocalTimer()
    model.compactOnly = true
    #expect(!model.canShowHydration)
    model.compactOnly = false
    model.presentationSuppressed = true
    #expect(!model.canShowHydration)
    model.presentationSuppressed = false
    model.flash(.brightness(0.5))
    #expect(model.canShowHydration)
}

@MainActor @Test func hydrationMigratesOldDisabledScheduleAndKeepsItsHistory() throws {
    let suite = "island.hydration.test.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let now = Date.now
    var oldSchedule = HydrationSchedule()
    oldSchedule.setInterval(25, at: now)
    oldSchedule.setEnabled(true, at: now)
    oldSchedule.acknowledge(at: now)
    oldSchedule.setEnabled(false, at: now)
    defaults.set(try JSONEncoder().encode(oldSchedule), forKey: "island.waterReminders")

    let reminders = HydrationReminders(defaults: defaults, at: now)
    #expect(reminders.schedule.intervalMinutes == 20)
    #expect(reminders.schedule.nextReminder == now.addingTimeInterval(1_200))
    #expect(reminders.schedule.acknowledgedCount(at: now) == 1)
    reminders.start { _ in true }
    reminders.stop()

    var updatedSchedule = reminders.schedule
    updatedSchedule.setEnabled(false, at: now)
    defaults.set(try JSONEncoder().encode(updatedSchedule), forKey: "island.waterReminders")
    let restarted = HydrationReminders(defaults: defaults, at: now)
    #expect(!restarted.schedule.isEnabled)
}

@MainActor @Test func hydrationDismissesAfterSevenSeconds() async throws {
    let suite = "island.hydration.test.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    let reminders = HydrationReminders(defaults: defaults, at: .now.addingTimeInterval(-1_201))
    defer {
        reminders.stop()
        defaults.removePersistentDomain(forName: suite)
    }
    let shownAt = Date.now
    reminders.start { _ in true }
    let expires = try #require(reminders.promptExpiry)
    #expect(reminders.isShowing)
    #expect((7..<7.5).contains(expires.timeIntervalSince(shownAt)))
    try await Task.sleep(for: .seconds(8))
    #expect(!reminders.isShowing)
}
