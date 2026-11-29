import SwiftUI

struct StudyPanel: View {
    let store: StudyTracker

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Must-do radar", systemImage: "checklist").font(.headline)
                Spacer()
                if store.busy { ProgressView().controlSize(.small) }
                if store.authenticated {
                    Button("Add task", systemImage: "plus") { editor(nil) }
                }
                if store.authenticated {
                    Button("Sign out") { Task { await store.signOut() } }
                } else { Button("Connect", action: connect) }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.mint)
            if !store.message.isEmpty {
                Text(store.message).font(.caption).foregroundStyle(.orange).lineLimit(2)
            }
            if store.authenticated {
                let today = StudyTracker.day()
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Today · \(store.today.count - store.pending.count)/\(store.today.count) complete")
                            .font(.caption.bold()).foregroundStyle(.secondary)
                        if store.today.isEmpty { Text("No must-dos scheduled today.").font(.callout) }
                        else if store.pending.isEmpty { Label("All done for today", systemImage: "checkmark.seal").foregroundStyle(.mint) }
                        rows(store.today)
                        let overdue = store.tasks.filter { !$0.complete && $0.date < today }
                        if !overdue.isEmpty {
                            Text("Overdue").font(.caption.bold()).foregroundStyle(.orange)
                            rows(overdue)
                        }
                        let future = store.tasks.filter { !$0.complete && $0.date > today }
                        if !future.isEmpty {
                            Text("Upcoming must-dos").font(.caption.bold()).foregroundStyle(.secondary)
                            rows(future)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text("Connect your Study_Tracker account to see today’s tasks.").font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .disabled(store.busy)
    }

    private func rows(_ tasks: [StudyTask]) -> some View {
        ForEach(tasks.sorted { ($0.date, $0.time ?? "99", $0.text) < ($1.date, $1.time ?? "99", $1.text) }) { task in
            HStack {
                Button {
                    Task { await store.change(["action": "complete", "id": task.id, "done": !task.complete]) }
                } label: {
                    Image(systemName: task.complete ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(task.complete ? Color.mint : .secondary)
                        .contentTransition(.symbolEffect(.replace))
                }.accessibilityLabel("\(task.complete ? "Reopen" : "Complete") \(task.text)")
                Button { editor(task) } label: {
                    Text(task.text).strikethrough(task.complete).lineLimit(1)
                }.help(task.text)
                Spacer()
                Text(task.date == StudyTracker.day() ? task.time ?? "" : task.date).font(.caption.monospacedDigit())
                if let url = URL(string: store.origin)?.appendingPathComponent("calendar")
                    .appending(queryItems: [URLQueryItem(name: "date", value: task.date), URLQueryItem(name: "task", value: task.id)]) {
                    Link(destination: url) { Image(systemName: "arrow.up.right") }
                        .accessibilityLabel("Open task in Study_Tracker")
                }
            }.buttonStyle(.plain)
        }
    }

    private func connect() {
        let address = NSTextField(string: store.origin)
        address.placeholderString = "https://your-tracker.example"
        let username = NSTextField(string: "")
        username.placeholderString = "Username"
        let password = NSSecureTextField(string: "")
        password.placeholderString = "Password"
        if dialog("Connect Study_Tracker", button: "Sign in", fields: [address, username, password]) {
            Task { await store.signIn(address: address.stringValue, username: username.stringValue, password: password.stringValue) }
        }
    }

    private func editor(_ task: StudyTask?) {
        let version = store.displayedVersion
        let title = NSTextField(string: task?.text ?? "")
        title.placeholderString = "What needs doing?"
        let date = NSTextField(string: task?.date ?? StudyTracker.day())
        date.setAccessibilityLabel("Scheduled date, year-month-day")
        if dialog(task == nil ? "New must-do" : "Edit must-do", button: "Save", fields: [title, date]) {
            let id = task?.id ?? UUID().uuidString
            Task { await store.change(["action": task == nil ? "add" : "edit", "id": id,
                                       "text": title.stringValue, "date": date.stringValue], expectedVersion: version) }
        }
    }

    private func dialog(_ title: String, button: String, fields: [NSTextField]) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancel")
        let stack = NSStackView(views: fields)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        for field in fields { field.widthAnchor.constraint(equalToConstant: 300).isActive = true }
        stack.frame.size = stack.fittingSize
        alert.accessoryView = stack
        alert.window.initialFirstResponder = fields.first
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }
}
