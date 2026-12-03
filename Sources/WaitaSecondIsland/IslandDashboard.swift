import IslandCore
import SwiftUI

extension IslandView {
    func homeMediaRow(now: Date) -> some View {
        let split = model.homeShowsStudyColumn(at: now)
        let compact = split || model.pillWidth(at: now) < 360
        return Group {
            if model.homeHasDetailedLayout(at: now) {
                HStack(spacing: 14) {
                    homePlayer(now: now)
                    HomeStudyCalendar(store: model.study, now: now, showsMonth: model.pillWidth(at: now) >= 755,
                                      open: { model.studyShowsDeadlines = false; model.tab = .study },
                                      openDeadlines: { model.studyShowsDeadlines = true; model.tab = .study })
                        .frame(width: min(385, model.pillWidth(at: now) * 0.43))
                }
                .padding(.horizontal, 20)
                .padding(.top, 5)
            } else {
                compactHomeMedia(now: now, split: split, compact: compact)
            }
        }
    }

    private func compactHomeMedia(now: Date, split: Bool, compact: Bool) -> some View {
        HStack(spacing: 8) {
            if model.nowPlaying == nil {
                mediaEmptyRow(compact: compact)
            } else {
                mediaRow(now: now, compact: compact)
            }
            if split {
                StudyDeadlineButton(count: AgendaItem.approachingDeadlines(model.study.agenda, now: now).count) {
                    model.studyShowsDeadlines = true; model.tab = .study
                }
                HomeStudyGlance(store: model.study, now: now) { model.tab = .study }
                    .frame(width: 132)
            }
        }
        .padding(.horizontal, 16)
    }

    func utilityRow(now: Date) -> some View {
        Group {
            if model.homeHasDetailedLayout(at: now) {
                homeControlDock(now: now)
            } else {
                compactUtilities(now: now)
            }
        }
    }

    private func compactUtilities(now: Date) -> some View {
        HStack(spacing: 8) {
            volumeSlider()
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 11))
            if !model.homeShowsStudyColumn(at: now) {
                StudyDeadlineButton(count: AgendaItem.approachingDeadlines(model.study.agenda, now: now).count) {
                    model.studyShowsDeadlines = true; model.tab = .study
                }
                Button { model.tab = .study } label: {
                    Label("Study", systemImage: "calendar")
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 11))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Study")
            }
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 16)
    }

    private func homeControlDock(now: Date) -> some View {
        HStack(spacing: 14) {
            HStack(spacing: 2) {
                ForEach([IslandModel.Tab.focus, .shelf, .clipboard, .workspaces, .controls], id: \.self) { page in
                    homeShortcut(page, now: now)
                }
            }
            Divider().overlay(.white.opacity(0.10)).padding(.vertical, 9)
            VStack(alignment: .leading, spacing: 6) {
                Text(model.audioOutput.name ?? "Audio output")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary).lineLimit(1)
                volumeSlider()
            }
            .frame(width: min(220, model.pillWidth(at: now) * 0.28))
        }
        .padding(.horizontal, 13)
        .frame(height: 49)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.07)).allowsHitTesting(false) }
        .padding(.horizontal, 20)
    }

    private func homeShortcut(_ page: IslandModel.Tab, now: Date) -> some View {
        let subtitle: String? = switch page {
        case .focus: model.visibleSession.map { Clock.countdown(ms: $0.remainingMs(at: now)) }
        case .shelf: model.fileShelf.urls.isEmpty ? nil : "\(model.fileShelf.urls.count)"
        case .clipboard: model.clipboard.entries.isEmpty ? nil : "\(model.clipboard.entries.count)"
        case .workspaces: model.workspaces.store.items.isEmpty ? nil : "\(model.workspaces.store.items.count)"
        default: nil
        }
        return Button {
            model.tab = page
            if page == .workspaces { model.workspaces.requestKeyboard() }
        } label: {
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: page.symbol).font(.system(size: 16, weight: .medium))
                    if let subtitle {
                        Text(subtitle).font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.mint)
                    }
                }
                Text(page == .workspaces && model.pillWidth(at: now) < 700 ? "Tabs" : page.rawValue)
                    .font(.system(size: 10, weight: .medium)).lineLimit(1)
                    .foregroundStyle(.white.opacity(0.75))
            }
            .frame(maxWidth: .infinity, minHeight: 39)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(page.rawValue)
        .help("Open \(page.rawValue)")
    }
}

private struct HomeStudyCalendar: View {
    let store: StudyTracker
    let now: Date
    let showsMonth: Bool
    let open: () -> Void
    let openDeadlines: () -> Void
    @State private var selectedDay: Date?

    var body: some View {
        let selection = selectedDay ?? now
        let day = StudyTracker.day(selection)
        let tasks = (store.tasks + store.calendarTasks).filter { $0.date == day }
            .sorted { ($0.complete ? 1 : 0, $0.time ?? "99") < ($1.complete ? 1 : 0, $1.time ?? "99") }
        let agenda = store.upcoming.filter { $0.kind != "Optional" && AgendaItem.calendar.isDate($0.due, inSameDayAs: selection) }
        let marked = Set((store.tasks + store.calendarTasks).map(\.date) + store.upcoming.map { StudyTracker.day($0.due) })
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Label("Study", systemImage: "calendar").foregroundStyle(.mint)
                if store.offline { Text("Offline").foregroundStyle(.secondary) }
                if store.busy { ProgressView().controlSize(.small).accessibilityLabel("Updating Study") }
                Spacer()
                if store.authenticated {
                    StudyDeadlineButton(count: AgendaItem.approachingDeadlines(store.agenda, now: now).count, action: openDeadlines)
                }
                Button(action: open) {
                    Label("Open Study", systemImage: "arrow.up.right").labelStyle(.iconOnly)
                        .frame(width: 25, height: 23)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Open Study")
            }
            .font(.system(size: 12, weight: .semibold))
            if showsMonth {
                HStack(alignment: .top, spacing: 10) {
                    HomeStudyMonth(selection: binding, marked: marked)
                        .frame(width: 137)
                    Divider().overlay(.white.opacity(0.07))
                    taskList(selection, tasks: tasks, agenda: agenda)
                }
            } else {
                StudyWeekStrip(week: StudyWeek(containing: selection), selection: binding, marked: marked)
                Divider().overlay(.white.opacity(0.08))
                taskList(selection, tasks: tasks, agenda: agenda)
            }
            if !store.message.isEmpty {
                Text(store.message).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(1)
                    .help(store.message).accessibilityAddTraits(.updatesFrequently)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(height: 160)
        .background {
            RoundedRectangle(cornerRadius: 21).fill(
                LinearGradient(colors: [Color(red: 0.10, green: 0.16, blue: 0.145), Color(white: 0.075)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
        }
        .overlay { RoundedRectangle(cornerRadius: 21).strokeBorder(.white.opacity(0.10)).allowsHitTesting(false) }
    }

    private var binding: Binding<Date> {
        Binding(get: { selectedDay ?? now }, set: { selectedDay = $0 })
    }

    private func taskList(_ selection: Date, tasks: [StudyTask], agenda: [AgendaItem]) -> some View {
        let limit = showsMonth ? 3 : 2
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(AgendaItem.formatted(selection)).font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if store.authenticated, !tasks.isEmpty {
                    Text("\(tasks.filter(\.complete).count)/\(tasks.count) done")
                        .font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(.mint)
                }
            }
            if store.authenticated {
                if tasks.isEmpty && agenda.isEmpty {
                    Text("Nothing scheduled for this day.").foregroundStyle(.secondary).font(.system(size: 12))
                }
                VStack(spacing: 4) {
                    ForEach(tasks.prefix(limit)) { task in taskRow(task) }
                    ForEach(agenda.prefix(max(0, limit - tasks.count))) { item in
                        Button { store.open(item) } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "calendar.badge.clock").foregroundStyle(.mint)
                                Text(item.title).lineLimit(1)
                                Spacer(minLength: 0)
                                if !showsMonth { Text(item.kind).foregroundStyle(.secondary).lineLimit(1) }
                            }.frame(minHeight: 18)
                        }.buttonStyle(.plain).help(item.title)
                    }
                }.font(.system(size: 12))
            } else {
                Text("Connect Study_Tracker to see tasks and deadlines here.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Connect Study_Tracker", action: open).controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func taskRow(_ task: StudyTask) -> some View {
        let optional = task.type == "optional"
        let expectedVersion = optional ? store.planningVersion : store.displayedVersion
        return Button {
            Task {
                _ = await store.change(["action": "complete", "id": task.id, "done": !task.complete,
                                        "scope": "calendar"], expectedVersion: expectedVersion)
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: task.complete ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(task.complete ? .mint : .white.opacity(0.55))
                Text(task.text).lineLimit(1).foregroundStyle(task.complete ? .secondary : .primary)
                Spacer(minLength: 0)
                if let time = task.time { Text(time).monospacedDigit().foregroundStyle(.secondary) }
            }
            .frame(minHeight: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(store.busy || store.offline || expectedVersion == nil || (optional && !store.supportsPlanning))
        .accessibilityLabel(task.complete ? "Reopen \(task.text)" : "Complete \(task.text)")
        .help(task.text)
    }
}

private struct HomeStudyMonth: View {
    @Binding var selection: Date
    let marked: Set<String>
    private let calendar = AgendaItem.calendar
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 1), count: 7)

    var body: some View {
        let start = calendar.dateInterval(of: .month, for: selection)?.start ?? selection
        let leadingDays = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let length = calendar.range(of: .day, in: .month, for: start)?.count ?? 0
        let weekdays = calendar.veryShortStandaloneWeekdaySymbols
        let monthKey = StudyTracker.day(start).dropLast(2)
        let markedDays = Set(marked.lazy.filter { $0.hasPrefix(monthKey) }.compactMap { Int($0.suffix(2)) })
        var month = Date.FormatStyle().month(.abbreviated).year()
        month.timeZone = calendar.timeZone
        return VStack(spacing: 2) {
            HStack(spacing: 0) {
                arrow("chevron.left", increment: -1, label: "Previous month")
                Spacer(minLength: 0)
                Text(selection.formatted(month)).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                arrow("chevron.right", increment: 1, label: "Next month")
            }
            LazyVGrid(columns: columns, spacing: 1) {
                ForEach(0..<7) { index in
                    Text(weekdays[(index + calendar.firstWeekday - 1) % 7])
                        .font(.system(size: 8, weight: .medium)).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                ForEach(0..<42) { index in
                    let day = index - leadingDays
                    if (0..<length).contains(day), let date = calendar.date(byAdding: .day, value: day, to: start) {
                        dayButton(date, number: day + 1, hasWork: markedDays.contains(day + 1))
                    } else {
                        Color.clear.frame(height: 13).accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private func arrow(_ symbol: String, increment: Int, label: String) -> some View {
        Button {
            if let next = calendar.date(byAdding: .month, value: increment, to: selection) { selection = next }
        } label: {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold))
                .frame(width: 20, height: 17).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label).help(label)
    }

    private func dayButton(_ date: Date, number: Int, hasWork: Bool) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: selection)
        return Button { selection = date } label: {
            Text(number, format: .number).font(.system(size: 9, weight: selected ? .bold : .medium).monospacedDigit())
                .foregroundStyle(selected || hasWork ? .mint : .white.opacity(0.81))
                .frame(maxWidth: .infinity, minHeight: 13)
                .background(selected ? .mint.opacity(0.17) : .clear, in: RoundedRectangle(cornerRadius: 4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AgendaItem.formatted(date, style: .full))
        .accessibilityValue(hasWork ? "Work scheduled" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct HomeStudyGlance: View {
    let store: StudyTracker
    let now: Date
    let open: () -> Void

    private var formattedDate: String {
        var format = Date.FormatStyle().month(.abbreviated).day()
        format.timeZone = AgendaItem.calendar.timeZone
        return now.formatted(format)
    }

    var body: some View {
        let day = StudyTracker.day(now)
        let pending = store.tasks.filter { $0.date == day && !$0.complete }
            .sorted { ($0.time ?? "99") < ($1.time ?? "99") }
        return Button(action: open) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Image(systemName: "calendar").accessibilityHidden(true)
                    Text(formattedDate).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.65))
                Spacer(minLength: 0)
                Text(pending.first?.text ?? (store.authenticated ? "No must-dos today" : "Open Study"))
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(2)
                    .foregroundStyle(.white.opacity(0.94))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if store.authenticated, !pending.isEmpty {
                    Text("\(pending.count) pending")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.66))
                }
            }
            .padding(10)
            .frame(height: 100)
            .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 17))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open Study")
        .accessibilityValue(store.authenticated
                            ? "\(pending.count) must-dos pending today" + (pending.first.map { ", next \($0.text)" } ?? "")
                            : formattedDate)
    }
}

/// Original artwork for the preview record. It scales to both the tiny wing and the player sleeve.
struct DuskSleeve: View {
    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [Color(red: 0.22, green: 0.15, blue: 0.30),
                                  Color(red: 0.82, green: 0.40, blue: 0.34),
                                  Color(red: 0.99, green: 0.75, blue: 0.48)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width * 0.65, y: size.height)))
            let side = size.width
            let sun = CGRect(x: side * 0.48, y: side * 0.17, width: side * 0.32, height: side * 0.32)
            context.fill(Path(ellipseIn: sun), with: .color(Color(red: 1, green: 0.84, blue: 0.60)))
            for row in 0..<19 {
                let depth = Double(row) / 18
                var ridge = Path()
                for column in 0...68 {
                    let x = Double(column) / 68
                    let angle = (x * 1.48 + depth * 0.12) * .pi
                    let y = 0.38 + depth * 0.62 + 0.14 * sin(angle) + 0.055 * cos(angle * 2.4 + depth * 3)
                    let point = CGPoint(x: x * side, y: y * size.height)
                    if column == 0 { ridge.move(to: point) } else { ridge.addLine(to: point) }
                }
                ridge.addLine(to: CGPoint(x: side, y: size.height))
                ridge.addLine(to: CGPoint(x: 0, y: size.height))
                ridge.closeSubpath()
                context.fill(ridge, with: .color(Color(red: 0.30 - depth * 0.19, green: 0.18 - depth * 0.09, blue: 0.25 - depth * 0.09)))
                context.stroke(ridge, with: .color(.orange.opacity(0.5 - depth * 0.24)), lineWidth: side * 0.008)
            }
        }
        .accessibilityHidden(true)
    }
}
