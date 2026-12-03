import SwiftUI

/// The only information-entry form in Study's notch panel.
struct StudyHackathonQuickAdd: View {
    let store: StudyTracker
    let droppedURL: URL?
    let close: () -> Void
    @State private var name = ""
    @State private var website = ""
    @State private var registration = Date.now
    @State private var saving = false
    @State private var error = ""
    @State private var accountScope = ""
    @State private var version: Int?
    @State private var id = UUID().uuidString

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Add hackathon").font(.headline)
                Spacer()
                if saving { ProgressView().controlSize(.small) }
                Button("Cancel", action: close).disabled(saving)
                if store.canAddHackathons {
                    Button("Save hackathon") { Task { await save() } }
                        .buttonStyle(.borderedProminent).tint(.mint)
                        .disabled(saving || store.busy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || website.isEmpty)
                }
            }
            if store.canAddHackathons {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                    GridRow {
                        Text("Name").foregroundStyle(.secondary)
                        TextField("Hackathon name", text: $name)
                    }
                    GridRow {
                        Text("Website").foregroundStyle(.secondary)
                        TextField("https://…", text: $website).textContentType(.URL)
                    }
                    GridRow {
                        Text("Registration deadline").foregroundStyle(.secondary)
                        DatePicker("Registration deadline", selection: $registration, displayedComponents: [.date, .hourAndMinute])
                            .labelsHidden()
                    }
                }
                .textFieldStyle(.roundedBorder)
                Text("India time · Add submission details on the website.")
                    .font(.caption2).foregroundStyle(.secondary)
                if !error.isEmpty {
                    Text(error).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("This connection doesn’t support saving hackathons from the notch yet.")
                    .font(.callout)
                Button("Open hackathons in Chrome", systemImage: "arrow.up.right") { store.openWebsite("/hackathons") }
                    .buttonStyle(.bordered)
            }
        }
        .font(.callout)
        .padding(.vertical, 4)
        .environment(\.timeZone, AgendaItem.calendar.timeZone)
        .disabled(saving)
        .onAppear {
            website = droppedURL?.absoluteString ?? ""
            accountScope = store.reminderScope
            version = store.planningVersion
        }
    }

    private func save() async {
        guard let fields = StudyHackathonDraft.fields(name: name, website: website, registration: registration) else {
            error = "Enter a name up to 200 characters and a valid HTTP or HTTPS website."
            return
        }
        guard store.authenticated, accountScope == store.reminderScope, store.canAddHackathons, let version else {
            error = "The connection changed. Reopen Add hackathon and try again."
            return
        }
        saving = true
        defer { saving = false }
        if await store.addHackathon(id: id, fields: fields, expectedVersion: version) {
            close()
        } else {
            error = store.message.isEmpty ? "Couldn’t save. Try again." : store.message
            // A conflict refreshes the snapshot; keep this draft while allowing an explicit retry.
            self.version = store.planningVersion
        }
    }
}

enum StudyHackathonDraft {
    static func fields(name: String, website: String, registration: Date) -> [String: String]? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let website = website.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.utf16.count <= 200,
              let url = URL(string: website), ["https", "http"].contains(url.scheme?.lowercased()),
              url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
        return ["name": name, "url": website, "status": "Registration Pending", "registrationDeadline": registration.ISO8601Format()]
    }
}
