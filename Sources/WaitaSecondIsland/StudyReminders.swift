import AppKit
import CryptoKit
import Observation
@preconcurrency import UserNotifications

@MainActor @Observable
final class StudyReminders: NSObject, UNUserNotificationCenterDelegate {
    struct Rule: Codable {
        var manual: Date?
        var repeatOnce = false
    }
    private struct Preferences: Codable {
        var enabled = false
        var lead = 15
        var rules: [String: Rule] = [:]
    }
    private var preferences = Preferences()
    private var scope = ""
    private var entries: [AgendaItem] = []
    private var running = false
    private var generation = 0
    private var authorization: UNAuthorizationStatus?
    private let permissionWarning = "Notifications are disabled for Wait a Second Island in System Settings."
    private(set) var warning = ""
    var enabled: Bool { preferences.enabled }
    var lead: Int { preferences.lead }
    var present: ((AgendaItem) -> Bool)?
    var respond: (@MainActor (String, String, String) async -> Void)?
    private var center: UNUserNotificationCenter { .current() }
    private let prefix = "study.reminder."
    private func hash(_ key: String) -> String {
        SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func start() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        running = true
        center.delegate = self
        let snooze = UNNotificationAction(identifier: "later", title: "In 15 minutes")
        let hour = UNNotificationAction(identifier: "laterHour", title: "In one hour")
        let view = UNNotificationAction(identifier: "view", title: "View", options: .foreground)
        let done = UNNotificationAction(identifier: "done", title: "Complete", options: .foreground)
        let register = UNNotificationAction(identifier: "done", title: "Mark registered", options: .foreground)
        let submit = UNNotificationAction(identifier: "done", title: "Mark submitted", options: .foreground)
        let categories = [
            UNNotificationCategory(identifier: "study.task", actions: [view, snooze, done, hour], intentIdentifiers: []),
            UNNotificationCategory(identifier: "study.event", actions: [view, snooze, hour], intentIdentifiers: []),
            UNNotificationCategory(identifier: "study.registration", actions: [view, snooze, register, hour], intentIdentifiers: []),
            UNNotificationCategory(identifier: "study.submission", actions: [view, snooze, submit, hour], intentIdentifiers: []),
        ]
        center.setNotificationCategories(Set(categories))
    }

    func disconnect() {
        let formerScope = scope.isEmpty ? UserDefaults.standard.string(forKey: prefix + "activeAccount") ?? "" : scope
        UserDefaults.standard.removeObject(forKey: prefix + "activeAccount")
        generation += 1
        preferences = Preferences()
        scope = ""
        entries = []
        warning = ""
        guard running else { return }
        guard !formerScope.isEmpty else { return }
        Task {
            let requests = await center.pendingNotificationRequests()
            let delivered = await center.deliveredNotifications()
            guard scope != formerScope else { return }
            center.removePendingNotificationRequests(withIdentifiers: requests.filter {
                $0.content.userInfo["scope"] as? String == formerScope
            }.map(\.identifier))
            center.removeDeliveredNotifications(withIdentifiers: delivered.filter {
                $0.request.content.userInfo["scope"] as? String == formerScope
            }.map { $0.request.identifier })
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(data, forKey: prefix + hash(scope))
        }
    }

    func configure(enabled: Bool, lead: Int) async {
        guard running, !scope.isEmpty else { return }
        let account = scope
        if enabled {
            do {
                if await center.notificationSettings().authorizationStatus == .denied {
                    warning = permissionWarning
                    return
                }
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                guard scope == account else { return }
                if !granted { warning = "Allow notifications for Wait a Second Island in System Settings."; return }
            } catch { warning = error.localizedDescription; return }
        }
        warning = ""
        preferences.enabled = enabled
        preferences.lead = lead
        save()
        await reconcile()
    }

    func rule(for item: AgendaItem) -> Rule { preferences.rules[item.id] ?? Rule() }
    func set(_ item: AgendaItem, manual: Date?, repeatOnce: Bool) async {
        guard entries.contains(where: { $0.id == item.id }) else { return }
        preferences.rules[item.id] = Rule(manual: manual, repeatOnce: repeatOnce)
        save()
        await reconcile()
    }
    func snooze(_ item: AgendaItem, minutes: Int = 15) async {
        await set(item, manual: Date().addingTimeInterval(Double(minutes * 60)), repeatOnce: rule(for: item).repeatOnce)
    }

    func sync(scope: String, items: [AgendaItem]) async {
        guard running else { return }
        if self.scope != scope {
            self.scope = scope
            UserDefaults.standard.set(scope, forKey: prefix + "activeAccount")
            preferences = UserDefaults.standard.data(forKey: prefix + hash(scope))
                .flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
        }
        entries = items
        await reconcile()
    }

    static func schedule(_ entries: [AgendaItem], lead: Int, rules: [String: Rule], now: Date) -> [(Date, AgendaItem)] {
        var planned: [(Date, AgendaItem)] = []
        for item in entries {
            let rule = rules[item.id] ?? Rule()
            let advance = item.due.addingTimeInterval(-Double(lead * 60))
            let fire = rule.manual ?? advance
            if fire > now { planned.append((fire, item)) }
            if rule.repeatOnce {
                let followUp = fire.addingTimeInterval(3600)
                if followUp > now { planned.append((followUp, item)) }
            }
        }
        return Array(planned.sorted { ($0.0, $0.1.id) < ($1.0, $1.1.id) }.prefix(60))
    }

    private func reconcile() async {
        generation += 1
        let revision = generation
        let status = await center.notificationSettings().authorizationStatus
        guard generation == revision else { return }
        if status != authorization {
            authorization = status
            NSLog("[island] Study notification authorization: %ld", status.rawValue)
        }
        if status == .denied && enabled { warning = permissionWarning }
        if status == .authorized && warning == permissionWarning { warning = "" }
        let pending = await center.pendingNotificationRequests().filter { $0.content.userInfo["scope"] as? String == scope }
        guard generation == revision else { return }
        let validIDs = Set(entries.map(\.id))
        let delivered = await center.deliveredNotifications()
        guard generation == revision else { return }
        center.removeDeliveredNotifications(withIdentifiers: delivered.filter {
            let info = $0.request.content.userInfo
            return info["scope"] as? String == scope && (!enabled || !validIDs.contains(info["item"] as? String ?? ""))
        }.map { $0.request.identifier })
        let planned = enabled && status == .authorized ? Self.schedule(entries, lead: lead, rules: preferences.rules, now: Date()) : []
        var desired: [String: UNNotificationRequest] = [:]
        for (fire, item) in planned {
            let id = prefix + hash("\(scope)|\(item.id)|\(Int(fire.timeIntervalSince1970))")
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.kind + " · " + AgendaItem.formatted(item.due, time: .short)
            if let action = item.hackathonAction {
                content.categoryIdentifier = action.status == "Registered" ? "study.registration" : "study.submission"
            } else { content.categoryIdentifier = item.taskID == nil ? "study.event" : "study.task" }
            content.userInfo = ["scope": scope, "item": item.id]
            content.sound = .default
            var parts = Calendar.current.dateComponents([.year,.month,.day,.hour,.minute,.second], from: fire)
            parts.timeZone = .current
            desired[id] = UNNotificationRequest(identifier: id, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        }
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { desired[$0] == nil })
        for (id, request) in desired {
            guard generation == revision else { return }
            if pending.contains(where: { $0.identifier == id && $0.content.title == request.content.title &&
                $0.content.body == request.content.body && $0.content.categoryIdentifier == request.content.categoryIdentifier }) { continue }
            do { try await center.add(request) } catch { warning = error.localizedDescription }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let info = notification.request.content.userInfo
        guard let scope = info["scope"] as? String, let id = info["item"] as? String else { return [.banner, .sound] }
        return await MainActor.run {
            guard self.scope == scope, enabled, let item = entries.first(where: { $0.id == id }) else { return [] }
            if present?(item) == true { return [] }
            return [.banner, .sound]
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let account = info["scope"] as? String, let id = info["item"] as? String else { return }
        await respond?(account, id, response.actionIdentifier)
    }
}
