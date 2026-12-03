import SwiftUI

struct StudyWeekStrip: View {
    let week: StudyWeek
    @Binding var selection: Date
    let marked: Set<String>
    private var calendar: Calendar { AgendaItem.calendar }

    var body: some View {
        HStack(spacing: 2) {
            arrow("chevron.left", label: "Previous week", offset: -1)
            ForEach(week.days, id: \.self, content: dayButton)
            arrow("chevron.right", label: "Next week", offset: 1)
        }.buttonStyle(.plain)
    }

    private func dayButton(_ day: Date) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: selection)
        let today = calendar.isDateInToday(day)
        let hasWork = marked.contains(StudyTracker.day(day))
        let weekday = calendar.shortWeekdaySymbols[calendar.component(.weekday, from: day) - 1]
        return Button { selection = day } label: {
            VStack(spacing: 2) {
                Text(weekday.prefix(2)).font(.caption2).foregroundStyle(.secondary)
                Text("\(calendar.component(.day, from: day))")
                    .font(.system(size: 12, weight: selected || today ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(selected || today ? .mint : .primary)
                Circle().fill(hasWork ? Color.mint : .clear).frame(width: 3, height: 3)
            }
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(selected ? Color.mint.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(AgendaItem.formatted(day, style: .full))
        .accessibilityValue(hasWork ? "Work scheduled" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func arrow(_ symbol: String, label: String, offset: Int) -> some View {
        Button {
            if let next = calendar.date(byAdding: .weekOfYear, value: offset, to: selection) { selection = next }
        } label: {
            Image(systemName: symbol).font(.caption.bold())
                .frame(width: 26, height: 38).contentShape(Rectangle())
        }.accessibilityLabel(label)
    }
}
