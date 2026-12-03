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

@Test func studyDeadlineListExcludesPastDailyTasksCompletedItemsAndWeekAnchors() throws {
    let now = try #require(AgendaItem.date("2026-12-02", time: "16:00"))
    let tasks = [
        StudyTask(id: "past", text: "Past day", date: "2026-12-01", done: false, time: nil, type: "must"),
        StudyTask(id: "today", text: "Today", date: "2026-12-02", done: false, time: "09:00", type: "must"),
        StudyTask(id: "done", text: "Finished", date: "2026-12-02", done: true, time: nil, type: "must")
    ]
    let state: [String: Any] = [
        "hackathons": [["id": "event", "name": "Build", "status": "Registration Pending",
                        "registrationDeadline": "2026-12-02", "deadline": "2026-12-03"]],
        "weeklyTasks": [["id": "week", "text": "Weekly goal", "weekStart": "2026-12-02"]]
    ]
    let entries = tasks.compactMap(AgendaItem.task) + AgendaItem.project(state, today: "2026-12-02")
    let deadlines = AgendaItem.approachingDeadlines(entries + entries, now: now)
    #expect(deadlines.map(\.id) == ["Registration-event", "must-today", "Submission-event"])
    #expect(deadlines.map { $0.deadlineLabel(now: now) } == ["Today", "Today", "Tomorrow"])
}

@MainActor @Test func studyWebsiteRoutesStayOnConfiguredOriginAndPreserveSelectedDay() throws {
    let route = StudyWebsite.calendarRoute(day: "2026-12-03", taskID: "temporary & task")
    let url = try #require(StudyWebsite.url(origin: "https://tracker.example", route: route))
    let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
    #expect(parts.path == "/calendar")
    #expect(parts.queryItems?.first?.value == "2026-12-03")
    #expect(parts.queryItems?.last?.value == "temporary & task")
    #expect(StudyWebsite.url(origin: "https://tracker.example", route: "https://other.example/calendar") == nil)
    #expect(StudyWebsite.url(origin: "https://tracker.example", route: "https://tracker.example:444/calendar") == nil)
    #expect(StudyWebsite.url(origin: "https://tracker.example", route: "https://user@tracker.example/calendar") == nil)
    #expect(StudyWebsite.url(origin: "http://localhost:3000", route: "/") != nil)
}

@Test func studyQuickHackathonOnlyWritesTheRequestedFields() throws {
    let due = try #require(AgendaItem.date("2026-12-03", time: "23:59"))
    let fields = try #require(StudyHackathonDraft.fields(name: " Build ", website: " https://event.example ", registration: due))
    #expect(fields == ["name": "Build", "url": "https://event.example", "status": "Registration Pending",
                       "registrationDeadline": "2026-12-03T18:29:00Z"])
    #expect(StudyHackathonDraft.fields(name: "", website: "https://event.example", registration: due) == nil)
    #expect(StudyHackathonDraft.fields(name: "Build", website: "file:///tmp/event", registration: due) == nil)
    #expect(StudyHackathonDraft.fields(name: "Build", website: "https://user:secret@event.example", registration: due) == nil)
}

@Test func legacyHackathonAddPreservesUnknownStateAndRejectsConflictsOrCapabilityDenial() throws {
    let snapshot: [String: Any] = ["accountId": "temporary-account", "version": 8, "state": [
        "hackathons": [["id": "old", "name": "Original", "futureField": ["kept": true]]],
        "weeklyChecklist": [["id": "task", "done": false]], "futureCollection": ["untouched": 42]
    ]]
    let fields = ["name": "Build", "url": "https://event.example", "registrationDeadline": "2026-12-03", "status": "Registration Pending"]
    let payload = try #require(StudyLegacyHackathonAdd.payload(snapshot: snapshot, accountID: "temporary-account", expectedVersion: 8, id: "new", fields: fields))
    #expect(payload["baseVersion"] as? Int == 8)
    let state = try #require(payload["state"] as? [String: Any])
    let original = try #require(snapshot["state"] as? [String: Any])
    #expect(NSDictionary(dictionary: state["futureCollection"] as! [String: Any]).isEqual(to: original["futureCollection"] as! [String: Any]))
    let rows = try #require(state["hackathons"] as? [[String: Any]])
    #expect(rows.count == 2)
    #expect(NSDictionary(dictionary: rows[0]).isEqual(to: (original["hackathons"] as! [[String: Any]])[0]))
    #expect(rows[1]["registrationDeadline"] as? String == "2026-12-03")
    #expect(StudyLegacyHackathonAdd.payload(snapshot: snapshot, accountID: "changed-account", expectedVersion: 8, id: "new", fields: fields) == nil)
    #expect(StudyLegacyHackathonAdd.payload(snapshot: snapshot, accountID: "temporary-account", expectedVersion: 7, id: "new", fields: fields) == nil)
    #expect(StudyLegacyHackathonAdd.payload(snapshot: snapshot, accountID: "temporary-account", expectedVersion: 8, id: "old", fields: fields) == nil)
    var restricted = snapshot
    restricted["capabilities"] = ["hackathons": false]
    #expect(StudyLegacyHackathonAdd.payload(snapshot: restricted, accountID: "temporary-account", expectedVersion: 8, id: "new", fields: fields) == nil)
}
