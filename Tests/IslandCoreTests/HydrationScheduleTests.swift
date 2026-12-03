import Foundation
import IslandCore
import Testing

private let start = Date(timeIntervalSince1970: 1_786_032_000)

@Test func hydrationScheduleDefersAndCoalescesOverdueReminders() throws {
    var schedule = HydrationSchedule()
    #expect(!schedule.isEnabled)
    #expect(schedule.intervalMinutes == 20)
    schedule.setEnabled(true, at: start)
    let due = try #require(schedule.nextReminder)
    #expect(due == start.addingTimeInterval(20 * 60))
    let earlyDelivery = schedule.deliverIfDue(at: due.addingTimeInterval(-1), canPresent: true)
    #expect(!earlyDelivery)

    let resumed = due.addingTimeInterval(7 * 60 * 60)
    let blockedDelivery = schedule.deliverIfDue(at: resumed, canPresent: false)
    #expect(!blockedDelivery)
    #expect(schedule.nextReminder == due)
    let saved = try JSONEncoder().encode(schedule)
    schedule = try JSONDecoder().decode(HydrationSchedule.self, from: saved)

    let resumedDelivery = schedule.deliverIfDue(at: resumed, canPresent: true)
    #expect(resumedDelivery)
    let extraDelivery = schedule.deliverIfDue(at: resumed, canPresent: true)
    #expect(!extraDelivery)
    #expect(schedule.nextReminder == resumed.addingTimeInterval(20 * 60))
}

@Test func hydrationSnoozeChangesOnlyOneDeadline() {
    var schedule = HydrationSchedule()
    schedule.setEnabled(true, at: start)
    schedule.setInterval(45, at: start)
    let due = start.addingTimeInterval(45 * 60)
    let delivery = schedule.deliverIfDue(at: due, canPresent: true)
    #expect(delivery)
    schedule.snooze(at: due)
    #expect(schedule.nextReminder == due.addingTimeInterval(5 * 60))
    #expect(schedule.intervalMinutes == 45)
    schedule.reset(at: due)
    #expect(schedule.nextReminder == due.addingTimeInterval(45 * 60))

    schedule.setEnabled(false, at: due)
    schedule.snooze(at: due)
    schedule.reset(at: due)
    #expect(schedule.nextReminder == nil)
    #expect(schedule.intervalMinutes == 45)
}

@Test func hydrationAcknowledgementsResetAtLocalMidnight() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 19_800)!
    let today = calendar.startOfDay(for: start)
    let tomorrow = today.addingTimeInterval(24 * 60 * 60)
    var schedule = HydrationSchedule()
    schedule.setEnabled(true, at: today)
    schedule.acknowledge(at: today, calendar: calendar)
    schedule.acknowledge(at: tomorrow.addingTimeInterval(-1), calendar: calendar)
    #expect(schedule.acknowledgedCount(at: today, calendar: calendar) == 2)
    #expect(schedule.acknowledgedCount(at: tomorrow, calendar: calendar) == 0)
    schedule.acknowledge(at: tomorrow, calendar: calendar)
    #expect(schedule.acknowledgedCount(at: tomorrow, calendar: calendar) == 1)
}
