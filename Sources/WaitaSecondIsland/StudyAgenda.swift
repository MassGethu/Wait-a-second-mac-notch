import Foundation

struct AgendaItem: Identifiable, Equatable {
    let id: String
    let title: String
    let kind: String
    let due: Date
    let route: String
    let taskID: String?
    var hackathonAction: HackathonAction? = nil

    struct HackathonAction: Equatable {
        let id: String
        let status: String
    }

    var completionTitle: String? {
        if taskID != nil { return "Complete" }
        if let action = hackathonAction { return "Mark " + action.status.lowercased() }
        return nil
    }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    static func date(_ value: String, time: String? = nil) -> Date? {
        if value.contains("T") {
            return try? Date.ISO8601FormatStyle(includingFractionalSeconds: value.contains(".")).parse(value)
        }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = calendar.timeZone
        format.dateFormat = "yyyy-MM-dd HH:mm"
        return format.date(from: value + " " + (time?.isEmpty == false ? time! : "09:00"))
    }

    static func formatted(_ date: Date, style: DateFormatter.Style = .medium, time: DateFormatter.Style = .none) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = style
        formatter.timeStyle = time
        return formatter.string(from: date)
    }

    static func task(_ task: StudyTask) -> Self? {
        guard !task.complete, let due = date(task.date, time: task.time) else { return nil }
        var link = URLComponents()
        link.path = "/calendar"
        link.queryItems = [.init(name: "date", value: task.date), .init(name: "task", value: task.id)]
        return .init(id: "must-" + task.id, title: task.text, kind: "Must-do", due: due,
                     route: link.string!, taskID: task.id)
    }

    static func project(_ state: [String: Any], today: String, canEditTasks: Bool = true, canEditHackathons: Bool = true) -> [Self] {
        typealias Row = [String: Any]
        func rows(_ name: String) -> [Row] { state[name] as? [Row] ?? [] }
        var result = [Self]()
        func add(_ row: Row, _ kind: String, _ title: String?, _ due: Date?, _ route: String,
                 taskID: String? = nil, hackathonAction: HackathonAction? = nil) {
            guard let id = row["id"] as? String, let title, !title.isEmpty, let due else { return }
            result.append(.init(id: kind + "-" + id, title: title, kind: kind, due: due, route: route, taskID: taskID,
                                hackathonAction: hackathonAction))
        }
        func plus(_ value: String?, _ days: Int) -> Date? {
            value.flatMap { date($0) }.flatMap { calendar.date(byAdding: .day, value: days, to: $0) }
        }
        for row in rows("topics") {
            let round = row["revisionCount"] as? Int ?? row["revisionStage"] as? Int ?? 0
            guard round < 2, row["revisionCompleted"] as? Bool != true else { continue }
            let base = row["date"] as? String ?? today
            let scheduled = (row["_nextRevision"] as? String).flatMap { date($0) }
            guard scheduled != nil || row["needsRevision"] as? Bool != false else { continue }
            let due = scheduled ?? (round == 0 ? plus(base, 4) : plus(row["lastRevised"] as? String ?? base, 10))
            add(row, "Revision", row["topicName"] as? String, due, "/revision")
        }
        for row in rows("contestWeeks") where row["completed"] as? Bool != true {
            let subject = rows("subjects").first { ($0["id"] as? String) == (row["subjectId"] as? String) }
            add(row, "Contest", subject?["name"] as? String ?? "Weekly contest", plus(row["weekStart"] as? String, 4), "/contest")
        }
        for row in rows("hackathons") where row["archived"] as? Bool != true {
            guard let id = row["id"] as? String else { continue }
            var components = URLComponents()
            components.path = "/hackathons/" + id
            guard let route = components.string else { continue }
            let name = row["name"] as? String
            let status = row["status"] as? String
            if status == "Registration Pending" {
                add(row, "Registration", name, (row["registrationDeadline"] as? String).flatMap { date($0) }, route,
                    hackathonAction: canEditHackathons ? .init(id: id, status: "Registered") : nil)
            }
            if status != "Submitted" {
                add(row, "Submission", name, (row["deadline"] as? String).flatMap { date($0) }, route,
                    hackathonAction: canEditHackathons ? .init(id: id, status: "Submitted") : nil)
                add(row, "Next hackathon action", row["nextAction"] as? String,
                    (row["nextActionDate"] as? String).flatMap { date($0) }, route)
            }
            add(row, "Hackathon event", name, (row["eventDate"] as? String).flatMap { date($0) }, route)
        }
        for row in rows("worksheets") where ["not started","in progress"].contains(row["status"] as? String ?? "") {
            add(row, "Worksheet", row["name"] as? String, (row["dueDate"] as? String).flatMap { date($0) }, "/worksheets")
        }
        for row in rows("weeklyTasks") where row["done"] as? Bool != true {
            add(row, "Week of", row["text"] as? String, (row["weekStart"] as? String).flatMap { date($0) }, "/")
        }
        for row in rows("weeklyChecklist") where row["done"] as? Bool != true {
            guard let type = row["type"] as? String, type != "must", let day = row["date"] as? String else { continue }
            let taskID = row["id"] as? String
            var route = URLComponents()
            route.path = "/calendar"
            route.queryItems = [.init(name: "date", value: day), .init(name: "task", value: taskID)]
            add(row, type.capitalized, row["text"] as? String, date(day, time: row["time"] as? String), route.string ?? "/calendar",
                taskID: canEditTasks && type == "optional" ? taskID : nil)
        }
        return result.sorted { ($0.due, $0.id) < ($1.due, $1.id) }
    }
}
