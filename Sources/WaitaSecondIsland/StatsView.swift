import Charts
import IslandCore
import SwiftUI

// The phone's Statistics and Insights screens, for the Mac. Same numbers and rules; Mac screen time
// replaces phone usage ("unlocks" for pickups).

private enum Palette {
    // Shared with the Chrome popup and the Android app (#0b0e18, #131826, #9c88f7, #7ed8be, #f2a15f).
    static let background = Color(red: 0.043, green: 0.055, blue: 0.094)
    static let card = Color(red: 0.075, green: 0.094, blue: 0.149)
    static let line = Color.white.opacity(0.06)
    static let purple = Color(red: 0.61, green: 0.53, blue: 0.97)
    static let lilac = Color(red: 0.72, green: 0.64, blue: 1.0)
    static let blue = Color(red: 0.42, green: 0.61, blue: 1.0)
    static let mint = Color(red: 0.49, green: 0.85, blue: 0.75)
    static let amber = Color(red: 0.95, green: 0.63, blue: 0.37)
    static let reels = Color(red: 0.86, green: 0.38, blue: 0.62)
    static let shorts = Color(red: 0.98, green: 0.45, blue: 0.35)
    static let secondary = Color.white.opacity(0.5)

    /// The phone's per-insight gradients (InsightsPanel.kt).
    static func gradient(_ kind: InsightKind) -> [Color] {
        func c(_ hex: UInt32) -> Color {
            Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }
        let pairs: [InsightKind: (UInt32, UInt32)] = [
            .regainedWeek: (0x1F8F7A, 0x2B5FB8), .scrollTrend: (0x7B5DEF, 0xB4489A), .lateNight: (0x22305E, 0x5A3C9E),
            .screenPace: (0x2F7FD8, 0x3AB39A), .peakScrollHour: (0xB0476E, 0x6A3FC0), .temptingApp: (0xD2694A, 0xA83E72),
            .topAppShare: (0x3F5BD6, 0x7B3FB8), .bestFocusDay: (0x2E8B57, 0x2F6FB0), .pickups: (0x8A5A1F, 0xB0476E),
            .firstPickup: (0xC98A2E, 0xC2506A)]
        let p = pairs[kind]!
        return [c(p.0), c(p.1)]
    }
}

struct StatsView: View {
    let model: StatsModel
    @State private var tab = Tab.statistics
    enum Tab: String, CaseIterable { case statistics = "Statistics", insights = "Insights", combined = "Combined" }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("", selection: $tab) { ForEach(Tab.allCases.filter { $0 != .combined || model.combined != nil }, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().frame(width: model.combined == nil ? 240 : 340)
                Spacer()
                if let updated = model.updated {
                    Text("Updated \(updated.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(Palette.secondary)
                }
                Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).help("Refresh")
            }
            .padding(.horizontal, 24).padding(.top, 36).padding(.bottom, 12)
            ScrollView { StatsPage(model: model, tab: tab) }
        }
        .onChange(of: model.combined == nil) { _, missing in if missing && tab == .combined { tab = .statistics } }
        .frame(minWidth: 640, minHeight: 560)
        .background(Palette.background)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

/// One tab's content, unscrolled (also what `--render-stats` saves as an image).
struct StatsPage: View {
    let model: StatsModel
    let tab: StatsView.Tab
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch tab {
            case .statistics: StatisticsTab(model: model)
            case .insights: InsightsTab(model: model)
            case .combined:
                if let stats = model.combined { CombinedTab(stats: stats) }
                else { Text("Combined activity is unavailable.") }
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 24)
    }
}

private struct CombinedTab: View {
    let stats: CombinedStats

    var body: some View {
        Card {
            Text("Combined activity · Last 30 days").font(.headline)
            Text("\(stats.focusMs / 60_000) min focus · \(stats.attempts) attempts · \(stats.redirects) redirects")
            Text("\(stats.reels) Reels · \(stats.shorts) Shorts").foregroundStyle(Palette.secondary)
        }
        ForEach(stats.devices, id: \.source) { device in
            Card {
                let name = ["android": "Android", "chrome": "Chrome", "mac": "Mac"][device.source] ?? device.source
                Text("\(name) · \(device.dates.count) of 30 days available").font(.headline)
                if device.dates.isEmpty {
                    Text("Activity unavailable.").foregroundStyle(Palette.secondary)
                } else {
                    Text("\(device.attempts) attempts · \(device.redirects) redirects · \(device.reels) Reels · \(device.shorts) Shorts")
                        .foregroundStyle(Palette.secondary)
                }
                if device.permissionMissing { Text("Android Usage Access is off.").foregroundStyle(Palette.amber) }
                if let screenMs = device.screenMs {
                    Text("\(screenMs / 60_000) min screen time").font(.headline)
                    ForEach(device.apps, id: \.name) { app in
                        HStack {
                            Text(app.name)
                            Spacer()
                            Text("\(app.ms / 60_000) min · \(app.opens) opens").foregroundStyle(Palette.secondary)
                        }
                    }
                } else if device.source != "chrome" { Text("Screen time unavailable.").foregroundStyle(Palette.secondary) }
            }
        }
    }
}

// MARK: - Statistics

private struct StatisticsTab: View {
    let model: StatsModel
    @State private var period = "week"
    @State private var doomDays = 7

    var body: some View {
        if let stats = model.stats {
            focus(stats)
            regained(stats)
        } else {
            Card { Text(model.connected ? "Loading browser statistics…" : "Open Chrome with Wait a Second to see focus, time regained and Reels & Shorts.")
                .foregroundStyle(Palette.secondary) }
        }
        screenTime
        if let stats = model.stats { doomscroll(stats) }
    }

    private var periods: [(String, String)] {
        let keys = model.days.range(ending: model.today, count: 7).reversed()
        return [("week", "Last 7 days")] + keys.enumerated().map { i, key in
            (key, i == 0 ? "Today" : i == 1 ? "Yesterday" : model.days.start(key)!.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
        }
    }

    @ViewBuilder private func focus(_ stats: IslandStats) -> some View {
        let selected = period == "week" ? Array(stats.days.suffix(7)) : stats.days.filter { $0.date == period }
        let sum = { (f: (IslandStats.Day) -> Int) in selected.reduce(0) { $0 + f($1) } }
        let focusMs = selected.reduce(Int64(0)) { $0 + $1.focusMs }
        Card {
            HStack(alignment: .top) {
                SectionTitle("Focus", Clock.duration(ms: focusMs))
                Spacer()
                Picker("", selection: $period) { ForEach(periods, id: \.0) { Text($0.1).tag($0.0) } }
                    .labelsHidden().pickerStyle(.menu).buttonStyle(.borderless).fixedSize()
            }
            HStack(spacing: 32) {
                Metric("Caught", "\(sum(\.attempts))")
                Metric("Went back", "\(sum(\.redirects))", tint: Palette.mint)
                Metric("Continued", "\(sum(\.retyped))")
            }
            Chart(stats.days.suffix(7), id: \.date) { day in
                BarMark(x: .value("Day", shortDay(day.date)), y: .value("Minutes", Double(day.focusMs) / 60_000), width: .ratio(0.5))
                    .foregroundStyle(Palette.purple).cornerRadius(5)
            }
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { AxisValueLabel() } }
            .frame(height: 100)
            Text(["YouTube \(sum(\.youtube))", "Instagram \(sum(\.instagram))",
                  "\(sum(\.lightSessions)) Light · \(sum(\.strictSessions)) Strict",
                  sum(\.dmCheckins) > 0 ? "\(sum(\.dmCheckins)) check-ins (\(sum(\.dmWork)) work)" : nil]
                    .compactMap { $0 }.joined(separator: "   ·   "))
                .font(.caption).foregroundStyle(Palette.secondary)
        }
    }

    @ViewBuilder private func regained(_ stats: IslandStats) -> some View {
        let today = stats.days.last
        let week = stats.days.suffix(7).reduce(Int64(0)) { $0 + $1.regainedMs }
        let r = stats.regained
        let estimate = r.personalShortForm || r.personalOther
            ? "Each Go Back is credited with your usual scroll stretch (\(Clock.duration(ms: r.shortFormMs))) and \(Clock.duration(ms: r.otherMs)) for other videos, from your own history."
            : "Each Go Back is credited with \(Clock.duration(ms: r.shortFormMs)) until there’s enough of your own history."
        Card {
            HStack(alignment: .top) {
                SectionTitle("Time regained today", "≈ \(Clock.duration(ms: today?.regainedMs ?? 0))")
                Image(systemName: "info.circle").foregroundStyle(Palette.secondary).help(estimate)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("This week").font(.caption).foregroundStyle(Palette.secondary)
                    Text("≈ \(Clock.duration(ms: week))").font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Palette.mint)
                }
            }
            if let t = today, t.regainedRedirects > 0 {
                Text(["\(t.regainedRedirects) Go \(t.regainedRedirects == 1 ? "Back" : "Backs")",
                      t.videosSkipped > 0 ? "≈ \(t.videosSkipped) videos skipped" : nil].compactMap { $0 }.joined(separator: " · "))
                    .font(.callout).foregroundStyle(Palette.secondary)
            }
        }
    }

    @ViewBuilder private var screenTime: some View {
        let today = model.mac[model.today]
        let yesterday = model.mac[model.days.adding(-1, to: model.today)]
        let total = today?.totalMs ?? 0
        Card {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle("Screen time today", Clock.duration(ms: total))
                if let y = yesterday?.totalMs, y > 0, total > 0 {
                    ChangeChip(percent: Int((total - y) * 100 / y), caption: "vs yesterday")
                }
                Spacer()
                if let f = today?.focusMs, f > 0 { Text("\(Clock.duration(ms: f)) during focus").font(.caption).foregroundStyle(Palette.mint) }
            }
            Chart(model.days.range(ending: model.today, count: 7), id: \.self) { key in
                BarMark(x: .value("Day", shortDay(key)), y: .value("Minutes", Double(model.mac[key]?.totalMs ?? 0) / 60_000), width: .ratio(0.5))
                    .foregroundStyle(Palette.blue).cornerRadius(5)
            }
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { AxisValueLabel() } }
            .frame(height: 90)
            HStack(spacing: 32) {
                Metric("Unlocks", today.map { "\($0.pickups)" } ?? "–")
                Metric("First unlock", today?.firstPickupMinute.map(InsightCopy.minuteLabel) ?? "–")
                Metric("11 pm – 5 am", Clock.duration(ms: (yesterday?.hourly[23] ?? 0) + (today?.hourly[0..<5].reduce(0, +) ?? 0)))
            }
            HourHeatmap(title: "By hour today", values: today?.hourly.map(Double.init) ?? Array(repeating: 0, count: 24), color: Palette.blue)
            let top = (today?.apps ?? [:]).filter { $0.value.foregroundMs >= 60_000 }.sorted { $0.value.foregroundMs > $1.value.foregroundMs }.prefix(4)
            if top.isEmpty {
                Text("Apps you use today appear here.").font(.callout).foregroundStyle(Palette.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(top), id: \.key) { id, usage in
                        AppRow(icon: model.icon(id), name: model.appName(id), time: Clock.duration(ms: usage.foregroundMs),
                               opens: usage.opens, fraction: Double(usage.foregroundMs) / Double(top.first!.value.foregroundMs))
                    }
                }
            }
        }
    }

    @ViewBuilder private func doomscroll(_ stats: IslandStats) -> some View {
        let trend = DoomscrollTrend(stats: stats)
        Card {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle("Reels & Shorts this week", "\(trend.weekVideos)")
                if let c = trend.changePercent { ChangeChip(percent: c, caption: "vs last week") }
                Spacer()
                Picker("", selection: $doomDays) { Text("7 days").tag(7); Text("30 days").tag(30) }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 150)
            }
            if !stats.trackingEnabled {
                Text("Counting is off. Turn it on from the island or the extension’s settings.")
                    .font(.callout).foregroundStyle(Palette.secondary)
            }
            Chart {
                ForEach(trend.days.suffix(doomDays), id: \.date) { day in
                    BarMark(x: .value("Day", doomDays == 7 ? shortDay(day.date) : String(day.date.suffix(2))), y: .value("Videos", day.reels.videos))
                        .foregroundStyle(by: .value("Platform", "Reels"))
                    BarMark(x: .value("Day", doomDays == 7 ? shortDay(day.date) : String(day.date.suffix(2))), y: .value("Videos", day.shorts.videos))
                        .foregroundStyle(by: .value("Platform", "Shorts"))
                }
            }
            .chartForegroundStyleScale(["Reels": Palette.reels, "Shorts": Palette.shorts])
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { AxisValueLabel() } }
            .frame(height: 100)
            HStack(spacing: 32) {
                Metric("Sec / video", trend.secondsPerVideo.map { "\($0)s" } ?? "–")
                Metric("Avg stretch", trend.averageStretchMs.map { Clock.elapsed(ms: $0) } ?? "–")
                Metric("Peak hour", trend.peakHour.map(InsightCopy.hourLabel) ?? "–")
                Metric("In focus", trend.inFocusPercent.map { "\($0)%" } ?? "–")
            }
            HourHeatmap(title: "When you scroll · 14 days", values: trend.hourly.map(Double.init), color: Palette.lilac)
            if trend.peakHour == nil {
                Text("Fills in as you scroll.").font(.caption).foregroundStyle(Palette.secondary)
            }
        }
    }

    private func shortDay(_ key: String) -> String {
        model.days.start(key)?.formatted(.dateTime.weekday(.abbreviated)) ?? key
    }
}

// MARK: - Insights

private struct InsightsTab: View {
    let model: StatsModel

    var body: some View {
        let insights = model.insights
        let week = model.stats?.days.suffix(7).reduce(Int64(0)) { $0 + $1.regainedMs } ?? 0
        Card {
            Text("Regained this week").font(.callout).foregroundStyle(Palette.secondary)
            Text("≈ \(Clock.duration(ms: week))").font(.system(size: 40, weight: .bold, design: .rounded)).foregroundStyle(Palette.mint)
            Text(week > 0
                 ? "Back for \(topic(model.stats?.goal))."
                 : "Appears after your first Go Back.").foregroundStyle(Palette.secondary)
        }
        let cards = insights.filter { $0.kind != .regainedWeek }.prefix(4)
        Text("What stands out").font(.headline).padding(.top, 4)
        if cards.isEmpty {
            Card { Text("Insights appear after a day or two of normal use.").foregroundStyle(Palette.secondary) }
        } else {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(Array(cards.enumerated()), id: \.offset) { _, insight in InsightCard(insight: insight, model: model) }
            }
        }
        recap
    }

    private func topic(_ goal: String?) -> String {
        guard let goal else { return "your goal" }
        return goal.hasPrefix("Study ") ? String(goal.dropFirst(6)) : goal
    }

    /// This week vs last week (the phone's recap rows).
    private var recap: some View {
        let thisWeek = model.days.range(ending: model.today, count: 7)
        let lastWeek = model.days.range(ending: model.days.adding(-7, to: model.today), count: 7)
        func perDay(_ keys: [String], _ f: (MacDay) -> Int64) -> Int64? {
            let values = keys.compactMap { model.mac[$0] }.filter { $0.totalMs > 0 }.map(f)
            return values.isEmpty ? nil : values.reduce(0, +) / Int64(values.count)
        }
        func browser(_ keys: [String], _ f: (IslandStats.Day) -> Int64) -> Int64? {
            guard let stats = model.stats else { return nil }
            return keys.compactMap { stats.day($0) }.map(f).reduce(0, +)
        }
        return Card {
            Text("This week vs last week").font(.headline)
            RecapRow(label: "Screen time / day", now: perDay(thisWeek, \.totalMs), before: perDay(lastWeek, \.totalMs), lowerIsBetter: true, format: Clock.duration)
            RecapRow(label: "Unlocks / day", now: perDay(thisWeek) { Int64($0.pickups) }, before: perDay(lastWeek) { Int64($0.pickups) }, lowerIsBetter: true) { "\($0)" }
            RecapRow(label: "Reels & shorts", now: browser(thisWeek) { Int64($0.videos) }, before: browser(lastWeek) { Int64($0.videos) }, lowerIsBetter: true) { "\($0)" }
            RecapRow(label: "Focus time", now: browser(thisWeek, \.focusMs), before: browser(lastWeek, \.focusMs), lowerIsBetter: false, format: Clock.duration)
        }
    }
}

private struct InsightCard: View {
    let insight: Insight
    let model: StatsModel

    var body: some View {
        let copy = InsightCopy.text(insight, appName: model.appName, days: model.days)
        VStack(alignment: .leading, spacing: 6) {
            Text(copy.title).font(.caption.weight(.semibold)).opacity(0.8)
            Text(copy.value).font(.system(size: 30, weight: .bold, design: .rounded))
            Text(copy.message).font(.callout).fixedSize(horizontal: false, vertical: true)
            if insight.spark.count > 1 {
                Chart(Array(insight.spark.enumerated()), id: \.offset) { i, v in
                    LineMark(x: .value("i", i), y: .value("v", v)).interpolationMethod(.catmullRom).foregroundStyle(.white.opacity(0.9))
                }
                .chartXAxis(.hidden).chartYAxis(.hidden).frame(height: 32)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
        .padding(16)
        .background(LinearGradient(colors: Palette.gradient(insight.kind), startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 18))
    }
}

// MARK: - Pieces

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct SectionTitle: View {
    let eyebrow: String, title: String
    init(_ eyebrow: String, _ title: String) { self.eyebrow = eyebrow; self.title = title }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(eyebrow).font(.callout).foregroundStyle(Palette.secondary)
            Text(title).font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
        }
    }
}

private struct Metric: View {
    let label: String, value: String, note: String?, tint: Color
    init(_ label: String, _ value: String, note: String? = nil, tint: Color = .white) { self.label = label; self.value = value; self.note = note; self.tint = tint }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(tint)
            Text(label).font(.caption).foregroundStyle(Palette.secondary)
            if let note { Text(note).font(.caption2).foregroundStyle(Palette.secondary) }
        }
    }
}

/// "▼ 12%" in mint when lower, "▲ 12%" in amber when higher (the phone's change chip).
private struct ChangeChip: View {
    let percent: Int, caption: String
    var body: some View {
        HStack(spacing: 4) {
            Text(InsightCopy.change(percent)).font(.caption.weight(.bold)).foregroundStyle(percent <= 0 ? Palette.mint : Palette.amber)
            Text(caption).font(.caption).foregroundStyle(Palette.secondary)
        }
    }
}

private struct HourHeatmap: View {
    let title: String, values: [Double], color: Color
    var body: some View {
        let top = max(values.max() ?? 0, 1)
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(Palette.secondary)
            HStack(spacing: 3) {
                ForEach(0..<24, id: \.self) { h in
                    RoundedRectangle(cornerRadius: 3).fill(color.opacity(0.07 + 0.93 * (values[safe: h] ?? 0) / top))
                        .frame(height: 16).help("\(InsightCopy.hourLabel(h))")
                }
            }
            HStack { ForEach(["12 am", "6 am", "12 pm", "6 pm"], id: \.self) { Text($0).font(.caption2).foregroundStyle(Palette.secondary); Spacer() } }
        }
    }
}

private struct AppRow: View {
    let icon: NSImage?, name: String, time: String, opens: Int, fraction: Double
    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let icon { Image(nsImage: icon).resizable() } else { Image(systemName: "app").resizable().foregroundStyle(Palette.secondary) }
            }
            .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(name).font(.callout.weight(.medium)).lineLimit(1)
                    Spacer()
                    Text(time).font(.callout.monospacedDigit())
                    Text("\(opens) \(opens == 1 ? "open" : "opens")").font(.caption).foregroundStyle(Palette.secondary).frame(width: 62, alignment: .trailing)
                }
                GeometryReader { g in
                    Capsule().fill(Palette.blue.opacity(0.55)).frame(width: max(4, g.size.width * fraction), height: 3)
                }.frame(height: 4)
            }
        }
    }
}

private struct RecapRow: View {
    let label: String, now: Int64?, before: Int64?, lowerIsBetter: Bool, format: (Int64) -> String
    init(label: String, now: Int64?, before: Int64?, lowerIsBetter: Bool, format: @escaping (Int64) -> String) {
        self.label = label; self.now = now; self.before = before; self.lowerIsBetter = lowerIsBetter; self.format = format
    }
    var body: some View {
        let percent: Int? = { guard let now, let before, before > 0 else { return nil }; return Int((now - before) * 100 / before) }()
        HStack {
            Text(label)
            Spacer()
            Text(now.map(format) ?? "–").font(.body.weight(.medium).monospacedDigit())
            Group {
                if let p = percent {
                    let good = lowerIsBetter ? p <= 0 : p >= 0
                    Text(InsightCopy.change(p)).foregroundStyle(good ? Palette.mint : Palette.amber)
                } else { Text("–").foregroundStyle(Palette.secondary) }
            }
            .font(.caption.weight(.bold)).frame(width: 64, alignment: .trailing)
        }
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
