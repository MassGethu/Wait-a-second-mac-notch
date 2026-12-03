import AppKit
import Observation

struct StudyTask: Decodable, Identifiable {
    let id: String
    let text: String
    let date: String
    let done: Bool?
    let time: String?
    let type: String?
    var complete: Bool { done == true }
}

private struct ChecklistSnapshot: Decodable {
    let accountId: String
    let version: Int
    let items: [StudyTask]
}

private final class TrackerTransport: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@Observable @MainActor
final class StudyTracker {
    private(set) var tasks: [StudyTask] = []
    private(set) var busy = false
    private(set) var authenticated = false
    private(set) var message = ""
    private(set) var upcoming: [AgendaItem] = []
    private(set) var calendarTasks: [StudyTask] = []
    private(set) var weeklyGoals: [WeeklyStudyGoal] = []
    private(set) var hackathons: [StudyHackathon] = []
    private(set) var supportsPlanning = false
    private(set) var canManageHackathons = false
    private(set) var legacyHackathonAdd = false
    var canAddHackathons: Bool { canManageHackathons || legacyHackathonAdd }
    private(set) var offline = false
    let reminders = StudyReminders()
    private var agendaVersion: Int?
    private var agendaDay: String?
    private(set) var accountID = ""
    var agenda: [AgendaItem] { tasks.compactMap(AgendaItem.task) + upcoming }
    var reminderScope: String { origin + "|" + accountID }

    private func clearAccount() {
        authenticated = false
        tasks = []
        upcoming = []
        calendarTasks = []
        weeklyGoals = []
        hackathons = []
        supportsPlanning = false
        canManageHackathons = false
        legacyHackathonAdd = false
        offline = false
        agendaVersion = nil
        agendaDay = nil
        accountID = ""
        reminders.disconnect()
    }
    private var version = 0
    private(set) var origin = UserDefaults.standard.string(forKey: "studyTrackerOrigin") ?? ""
    private let session = URLSession(configuration: .default, delegate: TrackerTransport(), delegateQueue: nil)

    nonisolated static func day(_ date: Date = Date()) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "Asia/Kolkata")
        format.dateFormat = "yyyy-MM-dd"
        return format.string(from: date)
    }

    var today: [StudyTask] {
        let date = Self.day()
        return tasks.filter { $0.date == date }.sorted { ($0.time ?? "99") < ($1.time ?? "99") }
    }
    var pending: [StudyTask] { today.filter { !$0.complete } }

    func start() {
        Task {
            while !Task.isCancelled {
                if !origin.isEmpty { await refresh() }
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    private func request(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> Data {
        guard let base = URL(string: origin) else { throw URLError(.badURL) }
        var request = URLRequest(url: base.appendingPathComponent(path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = method
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 401 { clearAccount() }
        guard (200..<300).contains(http.statusCode) else {
            let error = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            throw NSError(domain: "StudyTracker", code: http.statusCode, userInfo: [
                NSLocalizedDescriptionKey: error?["error"] as? String ?? "Tracker returned HTTP \(http.statusCode). Check the website address and API deployment."
            ])
        }
        return data
    }

    private func accept(_ data: Data) async throws {
        let snapshot = try JSONDecoder().decode(ChecklistSnapshot.self, from: data)
        if !accountID.isEmpty && accountID != snapshot.accountId { clearAccount() }
        tasks = snapshot.items
        version = snapshot.version
        accountID = snapshot.accountId
        authenticated = true
        offline = false
        message = ""
        let today = Self.day()
        if agendaVersion != version || agendaDay != today {
            do {
                let data = try await request("api/state")
                guard let doc = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      doc["accountId"] as? String == accountID, doc["version"] as? Int == version else {
                    throw URLError(.cannotParseResponse)
                }
                let state = doc["state"] as? [String: Any] ?? [:]
                let capabilities = doc["capabilities"] as? [String: Bool]
                supportsPlanning = capabilities?["planning"] == true
                canManageHackathons = capabilities?["hackathons"] == true
                let checklist: [StudyTask] = Self.rows("weeklyChecklist", from: state)
                calendarTasks = checklist.filter { $0.type == "optional" }
                weeklyGoals = Self.rows("weeklyTasks", from: state)
                hackathons = Self.rows("hackathons", from: state)
                legacyHackathonAdd = capabilities == nil && !hackathons.isEmpty
                upcoming = AgendaItem.project(state, today: today, canEditTasks: supportsPlanning, canEditHackathons: canManageHackathons)
                agendaVersion = version
                agendaDay = today
                NSLog("[island] Study_Tracker synced version %ld (%ld must-dos, %ld planning items)", version, tasks.count, upcoming.count)
            } catch {
                if authenticated { message = "Checklist synced. Upcoming work will refresh on the next connection." }
                else { throw error }
            }
        }
        await reminders.sync(scope: reminderScope, items: agenda)
    }

    func refresh() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do { try await accept(await request("api/state/checklist")) }
        catch {
            offline = error is URLError
            if message != error.localizedDescription {
                NSLog("[island] Study_Tracker refresh failed (%@ %ld)", (error as NSError).domain, (error as NSError).code)
            }
            message = error.localizedDescription
        }
    }

    func signIn(address: String, username: String, password: String) async {
        guard !busy else { return }
        guard let url = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil, ["", "/"].contains(url.path),
              url.scheme == "https" || (url.scheme == "http" && ["localhost","127.0.0.1","::1"].contains(host))
        else { message = "Enter the HTTPS address of your tracker, or a localhost development address."; return }
        clearAccount()
        origin = url.string!
        busy = true
        defer { busy = false }
        do {
            _ = try await request("api/auth/login", method: "POST", body: ["username": username, "password": password])
            UserDefaults.standard.set(origin, forKey: "studyTrackerOrigin")
            try await accept(await request("api/state/checklist"))
        } catch { message = error.localizedDescription }
    }

    @discardableResult
    func change(_ values: [String: Any], expectedVersion: Int? = nil) async -> Bool {
        await write("api/state/checklist", values, expectedVersion: expectedVersion)
    }

    @discardableResult
    func changeWeeklyGoal(_ values: [String: Any], expectedVersion: Int? = nil) async -> Bool {
        await write("api/state/weekly-tasks", values, expectedVersion: expectedVersion)
    }

    @discardableResult
    func changeHackathon(_ values: [String: Any], expectedVersion: Int? = nil) async -> Bool {
        await write("api/state/hackathons", values, expectedVersion: expectedVersion)
    }

    /// Older servers expose versioned whole-state saves but do not advertise field-level writes.
    @discardableResult
    func addHackathon(id: String, fields: [String: String], expectedVersion: Int) async -> Bool {
        if canManageHackathons {
            return await changeHackathon(["action": "add", "id": id, "fields": fields], expectedVersion: expectedVersion)
        }
        guard legacyHackathonAdd, !busy, authenticated else { return false }
        let account = accountID
        busy = true
        defer { busy = false }
        do {
            let data = try await request("api/state")
            guard let snapshot = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let payload = StudyLegacyHackathonAdd.payload(snapshot: snapshot, accountID: account,
                                                               expectedVersion: expectedVersion, id: id, fields: fields) else {
                throw NSError(domain: "StudyTracker", code: 409,
                              userInfo: [NSLocalizedDescriptionKey: "Study changed. Refresh and try saving again."])
            }
            _ = try await request("api/state", method: "PUT", body: payload)
            do { try await accept(await request("api/state/checklist")) }
            catch { message = "Saved. Changes will appear after the next sync." }
            return true
        } catch {
            let detail = error.localizedDescription
            if (error as NSError).code == 409 { try? await accept(await request("api/state/checklist")) }
            offline = error is URLError
            message = detail
            return false
        }
    }

    func complete(_ item: AgendaItem) async {
        let scope = reminderScope
        while busy && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
        guard !Task.isCancelled, authenticated, scope == reminderScope, agenda.contains(where: { $0.id == item.id }) else { return }
        if let taskID = item.taskID {
            await change(["action": "complete", "id": taskID, "done": true, "scope": "calendar"])
        } else if let action = item.hackathonAction, canManageHackathons,
                  agenda.contains(where: { $0.id == item.id && $0.hackathonAction == action }) {
            await changeHackathon(["action": "edit", "id": action.id, "fields": ["status": action.status]],
                                  expectedVersion: planningVersion)
        }
    }

    private func write(_ path: String, _ values: [String: Any], expectedVersion: Int?) async -> Bool {
        guard !busy, authenticated else { return false }
        busy = true
        defer { busy = false }
        var body = values
        body["accountId"] = accountID
        body["version"] = expectedVersion ?? version
        do {
            let saved = try await request(path, method: "PATCH", body: body)
            do {
                if path == "api/state/checklist" { try await accept(saved) }
                else { try await accept(await request("api/state/checklist")) }
            } catch {
                offline = error is URLError
                message = "Saved. Changes will appear after the next sync."
            }
            return true
        }
        catch {
            let detail = error.localizedDescription
            if (error as NSError).code == 409 { try? await accept(await request("api/state/checklist")) }
            offline = error is URLError
            message = detail
            return false
        }
    }

    private static func rows<Row: Decodable>(_ key: String, from state: [String: Any]) -> [Row] {
        let decoder = JSONDecoder()
        return (state[key] as? [[String: Any]] ?? []).compactMap { row in
            guard let data = try? JSONSerialization.data(withJSONObject: row) else { return nil }
            return try? decoder.decode(Row.self, from: data)
        }
    }

    func signOut() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await request("api/auth/logout", method: "POST")
            clearAccount()
            origin = ""
            message = ""
            UserDefaults.standard.removeObject(forKey: "studyTrackerOrigin")
        } catch { message = error.localizedDescription }
    }

    func open(_ item: AgendaItem) {
        guard let base = URL(string: origin), let url = URL(string: item.route, relativeTo: base)?.absoluteURL,
              url.host == base.host, url.scheme == base.scheme else { return }
        NSWorkspace.shared.open(url)
    }

    func openWebsite(_ route: String) {
        guard let url = StudyWebsite.url(origin: origin, route: route) else {
            message = "Connect Study Tracker to open its website."
            return
        }
        StudyWebsite.open(url) { [weak self] issue in self?.message = issue }
    }

    var displayedVersion: Int { version }
    var planningVersion: Int? { agendaVersion }
}
