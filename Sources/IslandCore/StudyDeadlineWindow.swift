import Foundation

/// Day-based deadline visibility; an elapsed time remains visible for the rest of its day.
public enum StudyDeadlineWindow {
    public static func daysUntil(_ due: Date, now: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                       to: calendar.startOfDay(for: due)).day ?? 0
    }

    public static func contains(_ due: Date, now: Date) -> Bool {
        (0...3).contains(daysUntil(due, now: now))
    }
}
