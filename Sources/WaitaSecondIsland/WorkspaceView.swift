import IslandCore
import SwiftUI

struct WorkspaceView: View {
    let workspaces: ChromeWorkspaces
    let study: StudyTracker
    let tint: Color
    @State private var query = ""
    @State private var name = ""
    @State private var scope: WorkspaceCaptureScope = .window
    @State private var editing: ChromeWorkspace?
    @State private var deleting: ChromeWorkspace?
    @State private var reminderDate = Date()

    private var studyScope: String {
        ChromeWorkspaces.taskScope(study.reminderScope)
    }

    private var studyTasks: [StudyTask] {
        var seen = Set<String>()
        return (study.tasks + study.calendarTasks).filter { seen.insert($0.id).inserted }
    }

    private var visibleItems: [ChromeWorkspace] {
        guard !query.isEmpty else { return workspaces.store.items }
        return workspaces.store.items.filter { item in
            item.name.localizedCaseInsensitiveContains(query) || item.notes.localizedCaseInsensitiveContains(query) ||
                item.windows.contains { window in
                    window.tabs.contains {
                        $0.title.localizedCaseInsensitiveContains(query) ||
                            $0.url.host?.localizedCaseInsensitiveContains(query) == true
                    }
                }
        }
    }

    private var canSave: Bool {
        workspaces.connection == .ready && !workspaces.busy &&
            !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.utf8.count <= 256
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let deleting {
                HStack {
                    Text("Remove \(deleting.name)?").font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer()
                    Button("Cancel") { self.deleting = nil }
                    Button("Remove", role: .destructive) {
                        if workspaces.store.remove(deleting.id) { self.deleting = nil }
                    }
                }
            } else if editing != nil {
                editForm
            } else {
                browserHeader
                if workspaces.connection == .ready { captureForm }
                if !workspaces.store.items.isEmpty {
                    TextField("Search saved tabs and workspaces", text: $query)
                        .textFieldStyle(.roundedBorder)
                }
                list
            }
            if let status = workspaces.store.error ?? workspaces.status {
                Text(status).font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(2)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 5)
        .controlSize(.small)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var browserHeader: some View {
        HStack(spacing: 7) {
            Image(systemName: "macwindow.on.rectangle").foregroundStyle(tint).accessibilityHidden(true)
            Text("Chrome Workspaces").font(.system(size: 13, weight: .semibold))
            Spacer()
            connectionLabel
        }
    }

    @ViewBuilder private var connectionLabel: some View {
        switch workspaces.connection {
        case .ready:
            Toggle("Auto snapshots", isOn: Binding(get: { workspaces.autoSnapshots }, set: workspaces.enableAutoSnapshots))
                .toggleStyle(.checkbox)
                .font(.system(size: 11))
                .help("Keep up to three recent Chrome snapshots on this Mac.")
        case .permission:
            Button("Set Up Tab Access", action: workspaces.openExtension)
                .help("Enable tab access under Mac app in the extension’s Settings.")
        case .disconnected, .connecting:
            Text(workspaces.connection == .connecting ? "Waiting for extension" : "Chrome disconnected")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var captureForm: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                TextField("Name a workspace", text: $name).textFieldStyle(.roundedBorder)
                Picker("Tabs", selection: $scope) {
                    ForEach(WorkspaceCaptureScope.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            HStack(spacing: 8) {
                Button("Save and Keep Open") { workspaces.capture(name: name, scope: scope, close: false) }
                    .tint(tint)
                    .buttonStyle(.borderedProminent)
                Button("Save and Close") { workspaces.capture(name: name, scope: scope, close: true) }
                    .help("Close eligible tabs after the workspace is saved.")
            }
            .disabled(!canSave)
        }
    }

    @ViewBuilder private var list: some View {
        if visibleItems.isEmpty {
            Text(workspaces.store.items.isEmpty ? "No saved workspaces" : "No matching workspaces")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else {
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(visibleItems) { item in workspaceRow(item) }
                }
            }
        }
    }

    private func workspaceRow(_ item: ChromeWorkspace) -> some View {
        HStack(spacing: 8) {
            Image(systemName: item.source == .recovery ? "clock.arrow.circlepath" : "folder")
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Text("\(item.tabCount) tabs · \(item.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if item.reminder != nil { Image(systemName: "bell").font(.system(size: 10)).accessibilityLabel("Reminder set") }
            Button("Restore") { workspaces.restore(item) }
                .disabled(workspaces.busy || workspaces.connection == .permission)
            Menu {
                Button("Edit Details") {
                    workspaces.requestKeyboard()
                    reminderDate = item.reminder ?? Date().addingTimeInterval(7 * 3_600)
                    editing = item
                }
                if let task = linkedTask(item), let entry = AgendaItem.task(task) {
                    Button("Open Linked Study Task") { study.open(entry) }
                }
                Button("Remove", role: .destructive) { deleting = item }
            } label: { Image(systemName: "ellipsis").frame(width: 22) }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Workspace actions")
        }
        .padding(.horizontal, 8)
        .frame(height: 35)
        .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 7))
    }

    private func linkedTask(_ item: ChromeWorkspace) -> StudyTask? {
        guard study.authenticated, item.studyScope == studyScope else { return nil }
        return studyTasks.first { $0.id == item.studyTaskID }
    }

    private var editForm: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Edit Workspace").font(.system(size: 13, weight: .semibold))
            TextField("Name", text: Binding(get: { editing?.name ?? "" }, set: { editing?.name = $0 }))
                .textFieldStyle(.roundedBorder)
            TextField("Notes", text: Binding(get: { editing?.notes ?? "" }, set: { editing?.notes = $0 }))
                .textFieldStyle(.roundedBorder)
            HStack {
                Toggle("Remind me", isOn: Binding(get: { editing?.reminder != nil }, set: {
                    editing?.reminder = $0 ? reminderDate : nil
                }))
                .toggleStyle(.checkbox)
                if editing?.reminder != nil {
                    DatePicker("Reminder time", selection: $reminderDate)
                        .labelsHidden()
                        .onChange(of: reminderDate) { _, date in editing?.reminder = date }
                }
                Spacer(minLength: 0)
            }
            if study.authenticated {
                Picker("Study task", selection: Binding(get: { editing.flatMap(linkedTask)?.id }, set: { selection in
                    editing?.studyTaskID = selection
                    editing?.studyScope = selection == nil ? nil : studyScope
                })) {
                    Text("None").tag(nil as String?)
                    ForEach(studyTasks) { task in Text(task.text).tag(Optional(task.id)) }
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { editing = nil }
                Button("Save Details") {
                    guard var updated = editing else { return }
                    updated.name = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.updatedAt = .now
                    updated.source = .saved
                    if workspaces.store.edit(updated) { editing = nil }
                }
                .buttonStyle(.borderedProminent)
                .tint(tint)
                .disabled(editing?.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false ||
                          (editing?.name.utf8.count ?? 0) > 256 || (editing?.notes.utf8.count ?? 0) > 2_000)
            }
        }
    }
}

struct WorkspaceReminderView: View {
    let workspace: ChromeWorkspace
    let workspaces: ChromeWorkspaces
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(workspace.name, systemImage: "bell.badge")
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(tint)
            HStack {
                Button("Resume") { workspaces.restore(workspace) }
                    .disabled(workspaces.busy || workspaces.connection == .permission)
                Button("In 15 Minutes") { workspaces.setReminder(workspace, date: .now.addingTimeInterval(900)) }
                Button("Dismiss") { workspaces.setReminder(workspace, date: nil) }
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
