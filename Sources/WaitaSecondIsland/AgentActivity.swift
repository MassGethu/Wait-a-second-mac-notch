import AppKit
import UserNotifications

@MainActor @Observable
final class AgentActivity {
    struct Run { let name: String; let started: Date }
    private var runs: [String: Run] = [:]
    var latest: Run? { runs.values.max { $0.started < $1.started } }
    var active: [(key: String, value: Run)] { runs.sorted { $0.value.started < $1.value.started } }
    private let codexTurns = CodexTurns()
    private var scanTask: Task<Void, Never>?
    private var token: NSObjectProtocol?
    var attention: (String) -> Void = { _ in }
    var finished: (String) -> Void = { _ in }
    private var requested = false
    static let event = Notification.Name("com.waitasecond.island.agent-turn")

    func listen() {
        scanTask = Task { [weak self, codexTurns] in
            while !Task.isCancelled {
                let events = await codexTurns.changes()
                guard let self else { return }
                for event in events {
                    self.receive(name: "Codex", id: event.id, action: event.action, date: event.date)
                }
                try? await Task.sleep(for: .seconds(3))
            }
        }
        token = DistributedNotificationCenter.default().addObserver(forName: Self.event, object: nil, queue: .main) { [weak self] note in
            guard let values = note.userInfo as? [String:String], let id = values["id"], let name = values["name"], let action = values["action"] else { return }
            MainActor.assumeIsolated { self?.receive(name: name, id: id, action: action) }
        }
    }

    func receive(name: String, id: String, action: String, date: Date = Date()) {
        let previousCount = runs.count
        defer { if runs.count != previousCount { NSLog("[island] Active agent sessions: %ld", runs.count) } }
        let key = name + "|" + id
        if action == "input" {
            attention(name)
            guard Bundle.main.bundleIdentifier != nil else { return }
            let content = UNMutableNotificationContent()
            content.title = "\(name) needs your input"
            content.body = "Return to the session to respond."
            content.sound = .default
            UNUserNotificationCenter.current().add(.init(identifier: "input-" + key, content: content, trigger: nil))
            return
        }
        if action == "start" {
            if runs[key] == nil { runs[key] = Run(name: name, started: date) }
            if !requested, Bundle.main.bundleIdentifier != nil {
                requested = true
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert,.sound]) { _,_ in }
            }
        } else if let run = runs.removeValue(forKey: key), action == "stop" {
            finished(name)
            guard Bundle.main.bundleIdentifier != nil else { return }
            let content = UNMutableNotificationContent()
            content.title = "\(name) finished"
            content.body = "Worked for \(max(1, Int(-run.started.timeIntervalSinceNow))) seconds."
            content.sound = .default
            UNUserNotificationCenter.current().add(.init(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    /// Hooks supply their session ID via stdin. The command also accepts an explicit run ID for other agents.
    static func post(_ args: [String]) -> Bool {
        guard args.count >= 2, ["start","stop","cancel","input"].contains(args[1]) else { return false }
        let id: String
        if args.count > 2 { id = args[2] }
        else {
            guard let payload = try? JSONSerialization.jsonObject(with: FileHandle.standardInput.readDataToEndOfFile()) as? [String:Any],
                  let session = payload["session_id"] as? String else { return false }
            id = session
        }
        DistributedNotificationCenter.default().postNotificationName(event, object: nil,
            userInfo: ["id":id, "name":args[0], "action":args[1]], deliverImmediately: true)
        return true
    }
}

import SwiftUI

struct AgentGlyph: View {
    let name: String
    var body: some View {
        Group {
            if let id = ["Codex":"com.openai.codex","Claude":"com.anthropic.claudefordesktop"][name],
               let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            } else {
                Image(systemName: name == "Claude" ? "sunburst.fill" : name == "Codex" ? "chevron.left.forwardslash.chevron.right" : "terminal")
            }
        }.frame(width: 18,height: 18).accessibilityLabel(name).help(name)
    }
}
