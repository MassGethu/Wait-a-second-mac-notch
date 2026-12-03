import AppKit
import SwiftUI

@MainActor
final class StudyEditorWindow: NSObject, NSWindowDelegate {
    static let shared = StudyEditorWindow()
    private(set) var window: NSWindow?

    func show(title: String, height: CGFloat, @ViewBuilder content: () -> some View) {
        if let window, window.isVisible {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            return
        }
        let frame = CGRect(x: 0, y: 0, width: 448, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: content().environment(\.timeZone, AgendaItem.calendar.timeZone))
        window.center()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func close() { window?.close() }

    func windowWillClose(_ notification: Notification) { window = nil }
}

private struct StudySaveForm<Fields: View>: View {
    let store: StudyTracker
    let fields: Fields
    let save: () async -> String?
    @State private var saving = false
    @State private var error = ""

    var body: some View {
        VStack(spacing: 0) {
            Form { fields }.formStyle(.grouped)
                .disabled(saving)
            Divider()
            HStack(spacing: 12) {
                if !error.isEmpty { Text(error).font(.callout).foregroundStyle(.red) }
                Spacer(minLength: 0)
                Button("Cancel") { StudyEditorWindow.shared.close() }.keyboardShortcut(.cancelAction).disabled(saving)
                Button("Save") {
                    let editor = StudyEditorWindow.shared.window
                    saving = true
                    Task {
                        if let issue = await save() { error = issue }
                        else if StudyEditorWindow.shared.window === editor { editor?.close() }
                        saving = false
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(saving || store.busy)
            }.padding(12)
        }
    }
}

struct StudyTaskEditor: View {
    let store: StudyTracker
    let task: StudyTask?
    let version: Int
    let scope: String
    let id: String
    @State private var title: String
    @State private var date: Date
    @State private var time: String
    @State private var type: String

    init(store: StudyTracker, task: StudyTask?, day: Date) {
        self.store = store
        self.task = task
        version = task?.type == "optional" ? store.planningVersion ?? store.displayedVersion : store.displayedVersion
        scope = store.reminderScope
        id = task?.id ?? UUID().uuidString
        _title = State(initialValue: task?.text ?? "")
        _date = State(initialValue: task.flatMap { AgendaItem.date($0.date) } ?? day)
        _time = State(initialValue: task?.time ?? "")
        _type = State(initialValue: task?.type ?? "must")
    }

    var body: some View {
        StudySaveForm(store: store, fields: VStack(alignment: .leading, spacing: 12) {
            TextField("Task", text: $title, prompt: Text("What needs doing?"))
            DatePicker("Scheduled date", selection: $date, displayedComponents: [.date])
            if store.supportsPlanning {
                TextField("Time (IST)", text: $time, prompt: Text("HH:mm (optional)"))
                Picker("Priority", selection: $type) {
                    Text("Must-do").tag("must")
                    Text("Optional").tag("optional")
                }
            }
        }, save: save)
    }

    private func save() async -> String? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let time = time.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.utf16.count <= 2000 else { return "Enter a task title up to 2,000 characters." }
        guard time.isEmpty || StudyDeadlineInput.validTime(time) else { return "Enter time as HH:mm in India time." }
        guard store.authenticated, store.reminderScope == scope else { return "The signed-in Study_Tracker account changed." }
        var fields: [String: Any] = ["action": task == nil ? "add" : "edit", "id": id, "text": title, "date": StudyTracker.day(date)]
        if store.supportsPlanning { fields.merge(["time": time, "type": type, "scope": "calendar"]) { _, new in new } }
        return await store.change(fields, expectedVersion: version) ? nil : store.editError
    }
}

struct StudyWeeklyGoalEditor: View {
    let store: StudyTracker
    let weekStart: String
    let version: Int
    let scope: String
    let id = UUID().uuidString
    @State private var title = ""

    init(store: StudyTracker, weekStart: Date) {
        self.store = store
        self.weekStart = StudyTracker.day(weekStart)
        version = store.planningVersion ?? store.displayedVersion
        scope = store.reminderScope
    }

    var body: some View {
        StudySaveForm(store: store, fields: VStack(alignment: .leading, spacing: 12) {
            TextField("Goal", text: $title, prompt: Text("What needs doing this week?"))
            Text("Week of \(weekStart)").foregroundStyle(.secondary)
        }, save: save)
    }

    private func save() async -> String? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.utf16.count <= 2000 else { return "Enter a goal up to 2,000 characters." }
        guard store.authenticated, store.reminderScope == scope else { return "The signed-in Study_Tracker account changed." }
        let fields: [String: Any] = ["action": "add", "id": id, "text": title, "weekStart": weekStart, "createdAt": StudyTracker.day()]
        return await store.changeWeeklyGoal(fields, expectedVersion: version) ? nil : store.editError
    }
}

struct StudyHackathonEditor: View {
    let store: StudyTracker
    let hackathon: StudyHackathon?
    let version: Int
    let scope: String
    let id: String
    @State private var name: String
    @State private var url: String
    @State private var status: String
    @State private var registration: String
    @State private var submission: String
    @State private var event: String
    @State private var nextAction: String
    @State private var milestone: String
    @State private var notes: String

    init(store: StudyTracker, hackathon: StudyHackathon?, droppedURL: URL? = nil) {
        self.store = store
        self.hackathon = hackathon
        version = store.planningVersion ?? store.displayedVersion
        scope = store.reminderScope
        id = hackathon?.id ?? UUID().uuidString
        _name = State(initialValue: hackathon?.name ?? "")
        _url = State(initialValue: hackathon?.url ?? droppedURL?.absoluteString ?? "")
        _status = State(initialValue: hackathon?.status ?? StudyHackathon.statuses[0])
        _registration = State(initialValue: StudyDeadlineInput.display(hackathon?.registrationDeadline))
        _submission = State(initialValue: StudyDeadlineInput.display(hackathon?.deadline))
        _event = State(initialValue: StudyDeadlineInput.display(hackathon?.eventDate))
        _nextAction = State(initialValue: hackathon?.nextAction ?? "")
        _milestone = State(initialValue: StudyDeadlineInput.display(hackathon?.nextActionDate))
        _notes = State(initialValue: hackathon?.notes ?? "")
    }

    var body: some View {
        StudySaveForm(store: store, fields: VStack(alignment: .leading, spacing: 12) {
            TextField("Name", text: $name)
            TextField("Official URL", text: $url, prompt: Text("https://"))
            Picker("Status", selection: $status) {
                ForEach(StudyHackathon.statuses, id: \.self) { Text($0).tag($0) }
            }
            Divider()
            Text("Dates use India time. Add a time if you know it.").font(.caption).foregroundStyle(.secondary)
            deadline("Registration deadline", $registration)
            deadline("Submission deadline", $submission)
            deadline("Event date", $event)
            TextField("Next action", text: $nextAction)
            deadline("Next action date", $milestone)
            TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...5)
        }, save: save)
    }

    private func deadline(_ title: String, _ value: Binding<String>) -> some View {
        TextField(title, text: value, prompt: Text("YYYY-MM-DD HH:mm"))
    }

    private func save() async -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.utf16.count <= 200 else { return "Enter an event name up to 200 characters." }
        guard let official = URL(string: url), ["http", "https"].contains(official.scheme?.lowercased()),
              official.host?.isEmpty == false, official.user == nil, official.password == nil else {
            return "Enter a valid HTTP or HTTPS event address."
        }
        guard store.authenticated, store.reminderScope == scope else { return "The signed-in Study_Tracker account changed." }
        let dates = [("registrationDeadline", registration, hackathon?.registrationDeadline), ("deadline", submission, hackathon?.deadline),
                     ("eventDate", event, hackathon?.eventDate), ("nextActionDate", milestone, hackathon?.nextActionDate)]
        var fields = ["name": name, "url": url, "status": status, "notes": notes, "nextAction": nextAction]
        for (key, input, previous) in dates {
            if input == StudyDeadlineInput.display(previous), let previous { fields[key] = previous }
            else if let value = StudyDeadlineInput.normalized(input) { fields[key] = value }
            else { return "Enter dates as YYYY-MM-DD, with optional HH:mm in India time." }
        }
        let payload: [String: Any] = ["action": hackathon == nil ? "add" : "edit", "id": id, "fields": fields]
        return await store.changeHackathon(payload, expectedVersion: version) ? nil : store.editError
    }
}

private extension StudyTracker {
    var editError: String { message.isEmpty ? "Study_Tracker is busy. Try saving again." : message }
}
