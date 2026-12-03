import AppKit
import Observation

struct StudyTask: Decodable, Identifiable {
    let id: String
    let text: String
    let date: String
    let done: Bool?
    let time: String?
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
    private var accountID = ""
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
        if http.statusCode == 401 { authenticated = false; tasks = []; accountID = "" }
        guard (200..<300).contains(http.statusCode) else {
            let error = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            throw NSError(domain: "StudyTracker", code: http.statusCode, userInfo: [
                NSLocalizedDescriptionKey: error?["error"] as? String ?? "Tracker returned HTTP \(http.statusCode). Check the website address and API deployment."
            ])
        }
        return data
    }

    private func accept(_ data: Data) throws {
        let snapshot = try JSONDecoder().decode(ChecklistSnapshot.self, from: data)
        tasks = snapshot.items
        version = snapshot.version
        accountID = snapshot.accountId
        authenticated = true
        message = ""
    }

    func refresh() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do { try accept(await request("api/state/checklist")) }
        catch { message = error.localizedDescription }
    }

    func signIn(address: String, username: String, password: String) async {
        guard !busy else { return }
        guard let url = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil, ["", "/"].contains(url.path),
              url.scheme == "https" || (url.scheme == "http" && ["localhost","127.0.0.1","::1"].contains(host))
        else { message = "Enter the HTTPS address of your tracker, or a localhost development address."; return }
        origin = url.string!
        authenticated = false
        tasks = []
        busy = true
        defer { busy = false }
        do {
            _ = try await request("api/auth/login", method: "POST", body: ["username": username, "password": password])
            UserDefaults.standard.set(origin, forKey: "studyTrackerOrigin")
            try accept(await request("api/state/checklist"))
        } catch { message = error.localizedDescription }
    }

    func change(_ values: [String: Any], expectedVersion: Int? = nil) async {
        guard !busy, authenticated else { return }
        busy = true
        defer { busy = false }
        var body = values
        body["accountId"] = accountID
        body["version"] = expectedVersion ?? version
        do { try accept(await request("api/state/checklist", method: "PATCH", body: body)) }
        catch {
            let detail = error.localizedDescription
            if (error as NSError).code == 409 { try? accept(await request("api/state/checklist")) }
            message = detail
        }
    }

    func signOut() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await request("api/auth/logout", method: "POST")
            authenticated = false
            tasks = []
            accountID = ""
            origin = ""
            message = ""
            UserDefaults.standard.removeObject(forKey: "studyTrackerOrigin")
        } catch { message = error.localizedDescription }
    }

    var displayedVersion: Int { version }
}
