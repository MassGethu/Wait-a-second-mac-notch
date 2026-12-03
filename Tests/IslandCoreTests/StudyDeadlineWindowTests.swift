import Foundation
import Testing
@testable import IslandCore

@Test func studyDeadlineWindowUsesIndiaDaysAndKeepsElapsedTimesToday() throws {
    let parse = Date.ISO8601FormatStyle()
    let now = try parse.parse("2026-12-02T18:00:00Z") // 23:30 IST
    #expect(StudyDeadlineWindow.contains(try parse.parse("2026-12-01T18:30:00Z"), now: now))
    #expect(!StudyDeadlineWindow.contains(try parse.parse("2026-12-01T18:29:59Z"), now: now))
    #expect(StudyDeadlineWindow.daysUntil(try parse.parse("2026-12-02T18:30:00Z"), now: now) == 1)
    #expect(StudyDeadlineWindow.contains(try parse.parse("2026-12-05T18:29:59Z"), now: now))
    #expect(!StudyDeadlineWindow.contains(try parse.parse("2026-12-05T18:30:00Z"), now: now))
    let afterMidnight = try parse.parse("2026-12-02T18:30:00Z")
    #expect(!StudyDeadlineWindow.contains(try parse.parse("2026-12-02T17:00:00Z"), now: afterMidnight))
}
