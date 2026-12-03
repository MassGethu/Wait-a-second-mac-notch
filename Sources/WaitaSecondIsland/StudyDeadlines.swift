import IslandCore
import SwiftUI

extension AgendaItem {
    static func approachingDeadlines(_ items: [Self], now: Date) -> [Self] {
        var seen = Set<String>()
        return items.filter {
            $0.kind != "Week of" && StudyDeadlineWindow.contains($0.due, now: now) && seen.insert($0.id).inserted
        }.sorted { ($0.due, $0.id) < ($1.due, $1.id) }
    }

    func deadlineLabel(now: Date) -> String {
        switch StudyDeadlineWindow.daysUntil(due, now: now) {
        case 0: "Today"
        case 1: "Tomorrow"
        case let days: "In \(days) days"
        }
    }
}

struct StudyDeadlineButton: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "exclamationmark")
                .font(.system(size: 14, weight: .bold))
                .frame(width: 28, height: 28)
                .background(count > 0 ? Color.orange.opacity(0.16) : Color.white.opacity(0.07), in: Circle())
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text(count > 99 ? "99+" : "\(count)")
                            .font(.system(size: 9, weight: .bold).monospacedDigit())
                            .foregroundStyle(.black)
                            .padding(.horizontal, 3).frame(minWidth: 14, minHeight: 14)
                            .background(.orange, in: Capsule())
                            .offset(x: 4, y: -4)
                    }
                }
                .foregroundStyle(count > 0 ? Color.orange : .secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Approaching deadlines")
        .accessibilityValue("\(count) deadlines from today through the next three days")
        .help("\(count) deadlines · today and the next 3 days")
    }
}

struct StudyDeadlineList: View {
    let store: StudyTracker
    let now: Date

    var body: some View {
        let items = AgendaItem.approachingDeadlines(store.agenda, now: now)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Approaching deadlines").font(.headline)
                Spacer()
                Text("Today + 3 days · India time").font(.caption).foregroundStyle(.secondary)
            }
            if store.offline { Text("Offline · last synced").font(.caption).foregroundStyle(.orange) }
            if items.isEmpty {
                Label("No deadlines coming up", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary).padding(.vertical, 12)
            }
            ForEach(items) { item in
                Button { store.openWebsite(item.route) } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "calendar.badge.exclamationmark")
                            .foregroundStyle(.orange).frame(width: 20)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title).font(.callout.weight(.medium)).foregroundStyle(.primary).lineLimit(2)
                            Text(item.kind).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(item.deadlineLabel(now: now)).font(.caption.weight(.semibold)).foregroundStyle(.orange)
                            Text(AgendaItem.formatted(item.due, time: .short))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 5).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.title), \(item.kind), \(item.deadlineLabel(now: now)). Open in Chrome")
                if item.id != items.last?.id { Divider().overlay(.white.opacity(0.06)) }
            }
        }
    }
}
