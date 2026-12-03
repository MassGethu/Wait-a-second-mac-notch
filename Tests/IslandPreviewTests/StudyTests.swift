import Foundation
import Testing
@testable import WaitaSecondIsland

@Test func studyCalendarMatchesMondayAndIndiaTimeAcrossTheDateBoundary() throws {
    let midnight = try #require(AgendaItem.date("2026-11-29T19:00:00Z"))
    let week = StudyWeek(containing: midnight)
    #expect(week.days.map(StudyTracker.day) == ["2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03",
                                               "2026-12-04", "2026-12-05", "2026-12-06"])
    #expect(StudyDeadlineInput.normalized("2026-12-02") == "2026-12-02")
    #expect(StudyDeadlineInput.normalized("2026-12-02 00:30") == "2026-12-01T19:00:00Z")
    #expect(StudyDeadlineInput.display("2026-12-01T19:00:00.000Z") == "2026-12-02 00:30")
    #expect(StudyDeadlineInput.normalized("2026-02-30") == nil)
    #expect(StudyDeadlineInput.normalized("2026-12-02 24:00") == nil)
}

@Test func studyHackathonAgendaKeepsEachMilestoneAndItsActionsSeparate() {
    let row = ["id": "event", "name": "Build", "status": "Registration Pending", "registrationDeadline": "2026-12-01",
               "eventDate": "2026-12-02", "deadline": "2026-12-03", "nextAction": "Prepare screenshots", "nextActionDate": "2026-12-02T04:30:00Z"]
    let entries = AgendaItem.project(["hackathons": [row]], today: "2026-11-30")
    #expect(entries.map(\.kind) == ["Registration", "Hackathon event", "Next hackathon action", "Submission"])
    #expect(entries.compactMap(\.completionTitle) == ["Mark registered", "Mark submitted"])
    var submitted = row
    submitted["status"] = "Submitted"
    #expect(AgendaItem.project(["hackathons": [submitted]], today: "2026-11-30").map(\.kind) == ["Hackathon event"])
}

@Test func planningMatchesTrackerDatesAndExclusions() throws {
    let state: [String: Any] = [
        "topics": [["id": "a", "topicName": "Vectors", "date": "2026-11-25"],
                   ["id": "b", "topicName": "Round two", "needsRevision": false, "_nextRevision": "2026-12-06"],
                   ["id": "c", "topicName": "Skipped", "needsRevision": false]],
        "contestWeeks": [["id": "contest", "weekStart": "2026-11-23", "subjectId": "s"]],
        "subjects": [["id": "s", "name": "Algebra"]],
        "hackathons": [["id": "h", "name": "Build", "status": "Registered", "deadline": "2026-11-29T20:30:00.000Z"],
                       ["id": "old", "name": "Submitted", "status": "Submitted", "deadline": "2026-11-29"]],
        "worksheets": [["id": "w", "name": "Worksheet", "status": "graded", "dueDate": "2026-12-01"]]
    ]
    let entries = AgendaItem.project(state, today: "2026-11-29")
    #expect(entries.map(\.title) == ["Algebra", "Vectors", "Build", "Round two"])
    #expect(AgendaItem.calendar.component(.day, from: try #require(entries.first).due) == 27)
    #expect(AgendaItem.calendar.component(.day, from: entries[2].due) == 30)
}

@MainActor @Test func snoozeReplacesOriginalAndSkipsElapsedReminders() {
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    let item = AgendaItem(id: "test", title: "Revision", kind: "Revision", due: now.addingTimeInterval(3600), route: "/revision", taskID: nil)
    #expect(StudyReminders.schedule([item], lead: 15, rules: [:], now: now).first?.0 == now.addingTimeInterval(2700))
    let snooze = now.addingTimeInterval(900)
    let rules = [item.id: StudyReminders.Rule(manual: snooze, repeatOnce: true)]
    #expect(StudyReminders.schedule([item], lead: 15, rules: rules, now: now).map(\.0) == [snooze, snooze.addingTimeInterval(3600)])
    #expect(StudyReminders.schedule([item], lead: 15, rules: rules, now: snooze).count == 1)
    #expect(StudyReminders.schedule([], lead: 15, rules: rules, now: now).isEmpty)
}
