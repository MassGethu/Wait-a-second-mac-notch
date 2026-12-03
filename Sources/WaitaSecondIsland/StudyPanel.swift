import SwiftUI

struct StudyPanel: View {
    let store: StudyTracker
    var workspaces: ChromeWorkspaces? = nil
    @Binding var showsDeadlines: Bool
    @State private var addingHackathon = false
    @State private var droppedHackathonURL: URL?
    private enum Page: String, CaseIterable { case today = "Today", calendar = "Calendar", week = "Week", upcoming = "Upcoming", hackathons = "Hackathons" }
    @State private var page: Page = .today
    @State private var selectedDay = Date.now
    @State private var hackathonDropTargeted = false

    private var week: StudyWeek { StudyWeek(containing: selectedDay) }
    private var currentWeekGoals: [WeeklyStudyGoal] {
        let start = week.days.first.map(StudyTracker.day)
        return store.weeklyGoals.filter { $0.weekStart == start }
    }
    private var showsHackathons: Bool { store.canManageHackathons || !store.hackathons.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if store.authenticated {
                    if showsDeadlines || addingHackathon {
                        Button("Back to Study", systemImage: "chevron.left") {
                            showsDeadlines = false
                            addingHackathon = false
                        }
                    } else {
                        ViewThatFits(in: .horizontal) {
                            pagePicker.pickerStyle(.segmented).labelsHidden().fixedSize()
                            pagePicker.pickerStyle(.menu).labelsHidden()
                        }
                    }
                } else { Label("Must-do radar", systemImage: "checklist").font(.headline) }
                Spacer()
                if store.busy { ProgressView().controlSize(.small) }
                if store.authenticated {
                    StudyDeadlineButton(count: AgendaItem.approachingDeadlines(store.agenda, now: .now).count) {
                        showsDeadlines.toggle()
                        addingHackathon = false
                    }
                    if !addingHackathon { addButton }
                    Menu("Study options", systemImage: "ellipsis.circle") {
                        Button("Reminder settings", systemImage: "bell") { settings() }
                        Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.refresh() } }
                        Button("Sign out") { Task { await store.signOut() } }
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).labelStyle(.iconOnly).fixedSize()
                } else { Button("Connect", action: connect) }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.mint)
            if !store.reminders.warning.isEmpty {
                HStack {
                    Text(store.reminders.warning).font(.caption).foregroundStyle(.orange)
                    Link("Settings", destination: URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
                }
            }
            if !store.message.isEmpty {
                Text((store.offline ? "Offline · " : "") + store.message)
                    .font(.caption).foregroundStyle(.orange).lineLimit(2)
            }
            if store.authenticated {
                if !showsDeadlines && !addingHackathon && page == .calendar {
                    StudyWeekStrip(week: week, selection: $selectedDay, marked: markedDays)
                } else if !showsDeadlines && !addingHackathon && page == .week {
                    HStack {
                        Button { moveWeek(-1) } label: { Image(systemName: "chevron.left") }
                            .accessibilityLabel("Previous week")
                        if let start = week.days.first {
                            Text("Week of \(AgendaItem.formatted(start))")
                                .font(.caption.bold())
                        }
                        Button { moveWeek(1) } label: { Image(systemName: "chevron.right") }
                            .accessibilityLabel("Next week")
                        Spacer()
                        Text("\(currentWeekGoals.filter(\.complete).count)/\(currentWeekGoals.count) goals complete")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }.buttonStyle(.plain)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        if addingHackathon {
                            StudyHackathonQuickAdd(store: store, droppedURL: droppedHackathonURL) { addingHackathon = false }
                        } else if showsDeadlines {
                            TimelineView(.periodic(from: .now, by: 60)) { context in
                                StudyDeadlineList(store: store, now: context.date)
                            }
                        } else {
                            switch page {
                            case .today: todayPage
                            case .upcoming: upcomingPage
                            case .calendar: calendarPage
                            case .week: weekPage
                            case .hackathons: hackathonPage
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
                .dropDestination(for: URL.self, action: acceptLink, isTargeted: { hackathonDropTargeted = $0 })
            } else {
                Text("Connect your Study_Tracker account to see today’s tasks.").font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .disabled(store.busy)
        .onChange(of: page) { _, _ in
            showsDeadlines = false
            addingHackathon = false
        }
        .onChange(of: store.authenticated) { _, authenticated in
            if !authenticated { page = .today; showsDeadlines = false; addingHackathon = false }
        }
    }

    private var pagePicker: some View {
        Picker("Study view", selection: $page) {
            ForEach(Page.allCases.filter { $0 != .hackathons || showsHackathons }, id: \.self) { Text($0.rawValue).tag($0) }
        }
    }

    private var markedDays: Set<String> {
        Set((store.tasks + store.calendarTasks).map(\.date) + store.upcoming.map { StudyTracker.day($0.due) })
    }

    private func moveWeek(_ offset: Int) {
        if let next = AgendaItem.calendar.date(byAdding: .weekOfYear, value: offset, to: selectedDay) { selectedDay = next }
    }

    @ViewBuilder private var addButton: some View {
        if page == .hackathons && !showsDeadlines {
            Button("Add hackathon", systemImage: "plus") {
                droppedHackathonURL = nil
                addingHackathon = true
            }.help("Add a hackathon here")
        } else {
            Button(page == .week && !showsDeadlines ? "Add goal on web" : "Add on web", systemImage: "arrow.up.right") {
                if page == .week && !showsDeadlines { store.openWebsite("/") }
                else {
                    store.openWebsite(StudyWebsite.calendarRoute(day: StudyTracker.day(page == .calendar ? selectedDay : .now)))
                }
            }.help("Open Study Tracker in a Chrome tab")
        }
    }

    @ViewBuilder private var todayPage: some View {
        let today = StudyTracker.day()
        Text("Today · \(store.today.count - store.pending.count)/\(store.today.count) complete")
            .font(.caption.bold()).foregroundStyle(.secondary)
        if store.today.isEmpty { Text("No must-dos scheduled today.").font(.callout) }
        else if store.pending.isEmpty { Label("All done for today", systemImage: "checkmark.seal").foregroundStyle(.mint) }
        rows(store.today)
        let scheduled = store.upcoming.filter { StudyTracker.day($0.due) == today }.sorted { $0.due < $1.due }
        if !scheduled.isEmpty {
            Text("Scheduled and due").font(.caption.bold()).foregroundStyle(.secondary)
            ForEach(scheduled, content: agendaRow)
        }
    }

    @ViewBuilder private var upcomingPage: some View {
        let today = StudyTracker.day()
        let entries = store.agenda.filter { StudyTracker.day($0.due) >= today }.sorted { ($0.due, $0.id) < ($1.due, $1.id) }
        if entries.isEmpty { Text("No upcoming work.").foregroundStyle(.secondary) }
        ForEach(entries, content: agendaRow)
    }

    @ViewBuilder private var calendarPage: some View {
        let day = StudyTracker.day(selectedDay)
        let tasks = (store.tasks + store.calendarTasks).filter { $0.date == day }
        let events = store.upcoming.filter { $0.kind != "Optional" && StudyTracker.day($0.due) == day }
        if tasks.isEmpty && events.isEmpty { Text("Nothing scheduled for this date.").foregroundStyle(.secondary) }
        rows(tasks)
        ForEach(events, content: agendaRow)
    }

    @ViewBuilder private var weekPage: some View {
        if currentWeekGoals.isEmpty { Text("No goals for this week.").foregroundStyle(.secondary) }
        if !store.supportsPlanning && store.planningVersion != nil {
            Text("Manage weekly goals on the website.").font(.caption).foregroundStyle(.secondary)
        }
        ForEach(currentWeekGoals) { goal in
            Button {
                Task {
                    await store.changeWeeklyGoal(["action": "complete", "id": goal.id, "done": !goal.complete],
                                                 expectedVersion: store.planningVersion)
                }
            } label: {
                Label(goal.text, systemImage: goal.complete ? "checkmark.circle.fill" : "circle")
                    .strikethrough(goal.complete).foregroundStyle(goal.complete ? .mint : .primary).lineLimit(1)
            }.buttonStyle(.plain).disabled(!store.supportsPlanning)
                .accessibilityLabel("\(goal.complete ? "Reopen" : "Complete") \(goal.text)")
        }
        let days = week.dayKeys()
        let scheduled = store.agenda.filter { days.contains(StudyTracker.day($0.due)) && $0.kind != "Week of" }
            .sorted { ($0.due, $0.id) < ($1.due, $1.id) }
        if !scheduled.isEmpty {
            Text("This week’s responsibilities").font(.caption.bold()).foregroundStyle(.secondary)
            ForEach(scheduled, content: agendaRow)
        }
    }

    @ViewBuilder private var hackathonPage: some View {
        let active = store.hackathons.filter { $0.archived != true }
        if active.isEmpty { Text("No hackathons yet.").font(.callout) }
        if !store.canManageHackathons {
            Text("Hackathon editing is unavailable on this connection.").font(.caption).foregroundStyle(.secondary)
        }
        ForEach(active) { event in
            HStack(spacing: 8) {
                Button { hackathonEditor(event) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.name).lineLimit(1)
                        Text(event.status).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }.buttonStyle(.plain).disabled(!store.canManageHackathons).help("Edit \(event.name)")
                Spacer()
                if let next = store.upcoming.first(where: { $0.hackathonAction?.id == event.id }) {
                    Text(AgendaItem.formatted(next.due))
                        .font(.caption).foregroundStyle(next.due < .now ? Color.orange : .secondary)
                    reminderButton(next)
                }
                if let url = event.officialURL {
                    Link(destination: url) { Image(systemName: "arrow.up.right") }.accessibilityLabel("Open official page for \(event.name)")
                }
            }
        }
        if store.canAddHackathons {
            Label("Drop an event link here", systemImage: "link.badge.plus")
                .font(.caption).foregroundStyle(hackathonDropTargeted ? .mint : .secondary)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        }
    }

    private func acceptLink(_ urls: [URL], _ location: CGPoint) -> Bool {
        guard page == .hackathons, store.canAddHackathons,
              let url = urls.first(where: { ["http", "https"].contains($0.scheme?.lowercased()) && $0.host != nil && $0.user == nil && $0.password == nil }) else { return false }
        droppedHackathonURL = url
        addingHackathon = true
        showsDeadlines = false
        return true
    }

    private func hackathonEditor(_ event: StudyHackathon?, droppedURL: URL? = nil) {
        StudyEditorWindow.shared.show(title: event == nil ? "New hackathon" : "Edit hackathon", height: 440) {
            StudyHackathonEditor(store: store, hackathon: event, droppedURL: droppedURL)
        }
    }

    private func rows(_ tasks: [StudyTask]) -> some View {
        ForEach(tasks.sorted { ($0.date, $0.time ?? "99", $0.text) < ($1.date, $1.time ?? "99", $1.text) }) { task in
            let editable = task.type != "optional" || store.supportsPlanning
            HStack {
                Button {
                    Task {
                        await store.change(["action": "complete", "id": task.id, "done": !task.complete, "scope": "calendar"],
                                           expectedVersion: task.type == "optional" ? store.planningVersion : store.displayedVersion)
                    }
                } label: {
                    Image(systemName: task.complete ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(task.complete ? Color.mint : .secondary)
                        .contentTransition(.symbolEffect(.replace))
                }.accessibilityLabel("\(task.complete ? "Reopen" : "Complete") \(task.text)").disabled(!editable)
                Button { editor(task) } label: {
                    Text(task.text).strikethrough(task.complete).lineLimit(1)
                }.help(task.text).disabled(!editable)
                Spacer()
                if task.type == "optional" { Text("Optional").font(.caption2).foregroundStyle(.secondary) }
                Text(page == .calendar || task.date == StudyTracker.day() ? task.time ?? "" : task.date).font(.caption.monospacedDigit())
                if let item = AgendaItem.task(task) { reminderButton(item) }
                if let url = URL(string: store.origin)?.appendingPathComponent("calendar")
                    .appending(queryItems: [URLQueryItem(name: "date", value: task.date), URLQueryItem(name: "task", value: task.id)]) {
                    Link(destination: url) { Image(systemName: "arrow.up.right") }
                        .accessibilityLabel("Open task in Study_Tracker")
                }
                if let workspaces, let linked = workspaces.linkedWorkspace(taskID: task.id, accountScope: store.reminderScope) {
                    Button("Restore workspace", systemImage: "macwindow.on.rectangle") { workspaces.restore(linked) }
                        .labelStyle(.iconOnly)
                        .help("Restore \(linked.name)")
                        .disabled(workspaces.busy || workspaces.connection == .permission)
                }
            }.buttonStyle(.plain)
        }
    }

    private func agendaRow(_ item: AgendaItem) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.kind).font(.caption2).foregroundStyle(.secondary)
                Button(item.title) { store.open(item) }.lineLimit(1)
            }
            Spacer()
            Text(AgendaItem.formatted(item.due, time: .short)).font(.caption)
                .foregroundStyle(!item.route.hasPrefix("/calendar") && item.due < Date() ? Color.orange : .secondary)
            reminderButton(item)
        }.buttonStyle(.plain)
    }

    private func reminderButton(_ item: AgendaItem) -> some View {
        Button {
            let picker = NSDatePicker()
            picker.datePickerElements = [.yearMonthDay, .hourMinute]
            picker.timeZone = AgendaItem.calendar.timeZone
            picker.minDate = Date()
            picker.dateValue = store.reminders.rule(for: item).manual ?? max(Date().addingTimeInterval(900), item.due)
            let repeatButton = NSButton(checkboxWithTitle: "Remind again one hour later", target: nil, action: nil)
            repeatButton.state = store.reminders.rule(for: item).repeatOnce ? .on : .off
            if dialog("Remind me · " + item.title, button: "Set reminder", fields: [picker, repeatButton]) {
                Task {
                    if !store.reminders.enabled { await store.reminders.configure(enabled: true, lead: store.reminders.lead) }
                    if store.reminders.enabled { await store.reminders.set(item, manual: picker.dateValue, repeatOnce: repeatButton.state == .on) }
                }
            }
        } label: { Image(systemName: "bell") }.accessibilityLabel("Set reminder for " + item.title)
    }

    private func settings() {
        let enabled = NSButton(checkboxWithTitle: "Notify me about scheduled work", target: nil, action: nil)
        enabled.state = store.reminders.enabled ? .on : .off
        let timing = NSPopUpButton()
        let minutes = [0, 15, 30, 60, 1440]
        timing.addItems(withTitles: ["At scheduled time", "15 minutes before", "30 minutes before", "1 hour before", "1 day before"])
        timing.selectItem(at: minutes.firstIndex(of: store.reminders.lead) ?? 1)
        if dialog("Study reminders", button: "Save", fields: [enabled, timing]) {
            Task { await store.reminders.configure(enabled: enabled.state == .on, lead: minutes[timing.indexOfSelectedItem]) }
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

    private func editor(_ task: StudyTask) {
        StudyEditorWindow.shared.show(title: "Edit task", height: store.supportsPlanning ? 245 : 175) {
            StudyTaskEditor(store: store, task: task, day: page == .calendar ? selectedDay : .now)
        }
    }

    private func dialog(_ title: String, button: String, fields: [NSView]) -> Bool {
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
