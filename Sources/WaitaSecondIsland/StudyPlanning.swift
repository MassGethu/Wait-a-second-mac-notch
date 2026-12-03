import Foundation

struct StudyWeek {
    let days: [Date]

    init(containing day: Date) {
        let calendar = AgendaItem.calendar
        let start = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
        days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    func dayKeys() -> Set<String> { Set(days.map(StudyTracker.day)) }
}

struct WeeklyStudyGoal: Decodable, Identifiable {
    let id: String
    let text: String
    let weekStart: String
    let done: Bool?

    var complete: Bool { done == true }
}

struct StudyHackathon: Decodable, Identifiable {
    static let statuses = ["Registration Pending", "Registered", "Brainstorming", "Idea Finalized",
                           "Planning", "Building", "Testing", "PPT / Submission Preparation", "Submitted"]
    let id: String
    let name: String
    let url: String
    let status: String
    let registrationDeadline: String?
    let deadline: String?
    let eventDate: String?
    let nextAction: String?
    let nextActionDate: String?
    let notes: String?
    let archived: Bool?

    var officialURL: URL? {
        guard let url = URL(string: url), ["https", "http"].contains(url.scheme?.lowercased()),
              url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
        return url
    }
}

enum StudyDeadlineInput {
    static func display(_ source: String?) -> String {
        guard let source, let date = AgendaItem.date(source) else { return source ?? "" }
        if !source.contains("T") { return source }
        let parts = AgendaItem.calendar.dateComponents([.hour, .minute], from: date)
        return StudyTracker.day(date) + String(format: " %02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    static func normalized(_ input: String) -> String? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return "" }
        let fields = value.split(separator: " ", omittingEmptySubsequences: false)
        guard fields.count <= 2, fields[0].count == 10 else { return nil }
        let day = String(fields[0])
        let time = fields.count == 2 ? String(fields[1]) : nil
        guard time == nil || validTime(time ?? ""), let date = AgendaItem.date(day, time: time),
              StudyTracker.day(date) == day else { return nil }
        return time == nil ? day : date.ISO8601Format()
    }

    static func validTime(_ time: String) -> Bool {
        time.range(of: #"^([01][0-9]|2[0-3]):[0-5][0-9]$"#, options: .regularExpression) != nil
    }
}
