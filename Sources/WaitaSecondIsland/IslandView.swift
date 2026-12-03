import IslandCore
import SwiftUI

private struct IslandReduceMotionKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var islandReduceMotion: Bool {
        get { self[IslandReduceMotionKey.self] }
        set { self[IslandReduceMotionKey.self] = newValue }
    }
}


/// The black pill wrapped around the camera notch.
///
/// Resting: `[left wing] [notch gap] [right wing]`, the same height as the notch.
///  - Doomscrolling: "12 reels" | camera | "4:30"   (this stretch)
///  - Focus session: "● Study DBMS" | camera | "24:59"
///  - Messaging check-in: "● Messages" | camera | "10 min", opened on its own with Work / Return
///  - Nothing going on: just the notch (black on black, so effectively invisible).
/// Expanded rows drop out below: today's total for ~2.6 s after each new video, and the
/// controls while the pointer is over the island.
struct IslandView: View {
    let model: IslandModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bounce: CGFloat = 1

    // The same accents as the Chrome popup and the Android app: Light #9c88f7, Strict #f2a15f, ready #7ed8be.
    private let purple = Color(red: 0.61, green: 0.53, blue: 0.97)
    private let strictOrange = Color(red: 0.95, green: 0.63, blue: 0.37)
    private let mint = Color(red: 0.49, green: 0.85, blue: 0.75)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !model.needsClock)) { context in
            surface(now: context.date)
        }
    }

    /// Shared with the native preview exporter so captures use the same layout as the panel.
    func surface(now: Date) -> some View {
        VStack(spacing: 0) {
                Button(action: model.toggleIsland) {
                    HStack(spacing: 0) {
                        if model.wingWidth > 0 {
                        headerLeading(now: now)
                            .frame(width: model.wingWidth, alignment: .leading)
                            .padding(.leading, IslandModel.wingPadding)
                        }
                        Color.clear.frame(width: model.notchWidth)
                        if model.wingWidth > 0 {
                        headerTrailing(now: now)
                            .frame(width: model.wingWidth, alignment: .trailing)
                            .padding(.trailing, IslandModel.wingPadding)
                        }
                    }
                    .frame(height: model.pillHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.hovered ? "Toggle island" : "Open island")

                .overlay(alignment: .leading) {
                    if model.hovered && model.dmCheckin == nil && (model.tab != .home || model.menuOpen) {
                        Button { model.menuOpen.toggle() } label: {
                            HStack(spacing: 6) {
                                Image(systemName: model.menuOpen ? "xmark" : "line.3.horizontal")
                                Text(model.tab.rawValue)
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 9).frame(height: 24)
                            .background(.white.opacity(0.10), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, IslandModel.wingPadding)
                        .accessibilityLabel(model.menuOpen ? "Close navigation" : "Open navigation, current page \(model.tab.rawValue)")
                    }
                }

                if model.expanded, let scroll = model.scrolling(at: now) {
                    Text(todayLine(scroll, now: now))
                        .font(.system(size: 13, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.bottom, 10)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                let rows = model.rows(at: now)
                if !rows.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(rows, id: \.self) { row in self.row(row, now: now).frame(height: model.height(for: row)) }
                    }
                    .padding(.bottom, 4)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .frame(width: model.pillWidth)
            .background(
                IslandShape(topFlare: model.wingWidth == 0 ? 0 : 6, bottomRadius: model.expanded || model.rowsShown(at: now) ? 20 : 12).fill(.black)
            )
            .overlay(alignment: .bottomLeading) {
                if !reduceMotion {
                    PlusOne(trigger: model.popCount)
                        .padding(.leading, IslandModel.wingPadding + 6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .fileShelfDropTarget(store: model.fileShelf) {
                model.hovered = true
                model.tab = .shelf
            }
            .scaleEffect(bounce, anchor: .top)
            .onChange(of: model.popCount) { _, _ in pulse() }
            .onChange(of: model.dmCheckin != nil) { _, due in if due { pulse() } }
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.90), value: model.pillWidth)
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.92), value: model.rows(at: now))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: model.hud)
            .environment(\.colorScheme, .dark)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder private func headerLeading(now: Date) -> some View {
        if model.hovered && model.dmCheckin == nil {
            Color.clear
        } else if model.hasContent || model.expanded || model.noticeUntil != nil {
            left(now: now)
        } else {
            Circle().fill(mint.opacity(0.8)).frame(width: 5, height: 5)
        }
    }

    @ViewBuilder private func headerTrailing(now: Date) -> some View {
        if model.hovered && model.dmCheckin == nil {
            if let b = model.battery {
                HStack(spacing: 4) {
                    Text("\(b.percent)%").monospacedDigit()
                    BatteryGlyph(percent: b.percent, charging: b.pluggedIn, tint: b.pluggedIn ? mint : .secondary)
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.68))
                .accessibilityLabel("Battery \(b.percent) percent")
            } else {
                Image(systemName: "chevron.up").font(.caption2).foregroundStyle(.secondary)
            }
        } else if model.hasContent || model.expanded || model.noticeUntil != nil {
            right(now: now)
        } else {
            Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)).foregroundStyle(.white.opacity(0.52))
        }
    }

    /// Android: grow to 1.06 in 110 ms, then overshoot back to 1.
    private func pulse() {
        guard !reduceMotion else { return }
        withAnimation(.easeOut(duration: 0.11)) { bounce = 1.06 }
        withAnimation(.spring(response: 0.26, dampingFraction: 0.45).delay(0.11)) { bounce = 1 }
    }

    // MARK: - Wings

    @ViewBuilder private func left(now: Date) -> some View {
        if model.dmCheckin != nil {
            HStack(spacing: 6) {
                Circle().fill(purple).frame(width: 7, height: 7)
                label("Messages")
            }
        } else if let i = model.showsIntervention(at: now) {
            // The choice is made in Chrome's overlay (retyping never leaves the browser); this only mirrors it.
            HStack(spacing: 6) {
                Circle().fill(strictOrange).frame(width: 7, height: 7)
                label(i.siteName)
            }
        } else if !model.hovered, let hud = model.hud {
            hudLeft(hud)
        } else if let scroll = model.scrolling(at: now) {
            label(scroll.count(scroll.videos))
        } else if let run = model.agent.latest {
            HStack(spacing: 3) {
                AgentGlyph(name: run.name)
                if model.agent.active.count > 1 { label("×\(model.agent.active.count)") }
            }
        } else if let s = model.visibleSession {
            HStack(spacing: 6) {
                Circle().fill(s.mode == .strict ? strictOrange : purple).frame(width: 7, height: 7)
                // During the Continue Anyway quiet period the goal gives way to its countdown.
                if let quiet = Quiet.label(until: model.quietUntil, nowMs: now.epochMs) {
                    label(quiet).opacity(0.75)
                } else {
                    label(s.topic).lineLimit(1).truncationMode(.tail)
                }
            }
        } else if let np = model.nowPlaying, np.playing {
            mediaLeft(np)
        } else {
            if let task = model.study.pending.first { label(task.text).lineLimit(1) }
            else { label("Wait a Second").opacity(0.8) }
        }
    }

    @ViewBuilder private func right(now: Date) -> some View {
        if let checkin = model.dmCheckin {
            label("\(checkin.minutes) min")
        } else if let i = model.showsIntervention(at: now) {
            label(i.resetting ? "Resetting…" : "In Chrome").opacity(0.7)
        } else if !model.hovered, let hud = model.hud {
            hudRight(hud)
        } else if let scroll = model.scrolling(at: now) {
            label(Clock.elapsed(ms: scroll.stretchMs(at: now.epochMs)))
        } else if let run = model.agent.latest {
            HStack(spacing: 6) {
                if let track = model.nowPlaying, track.playing {
                    mediaRight().help("\(track.title) · \(track.artist)").accessibilityLabel("Music playing")
                }
                label(Clock.elapsed(ms: Int64(max(0, now.timeIntervalSince(run.started)) * 1000)))
            }
        } else if let s = model.visibleSession {
            label(Clock.countdown(ms: s.remainingMs(at: now)))
        } else if let np = model.nowPlaying, np.playing {
            mediaRight()
        } else if !model.study.pending.isEmpty {
            label("\(model.study.pending.count) must-do")
        } else {
            HStack(spacing: 5) {
                Circle().fill(model.connected ? mint : Color.gray).frame(width: 6, height: 6)
                label(model.connected ? "Ready" : "Offline").opacity(0.8)
            }
        }
    }

    // MARK: - Messaging check-in (same choices as the in-page prompt; either one answers it)

    private func checkinRows(_ checkin: IslandSnapshot.DmCheckin) -> some View {
        VStack(spacing: 8) {
            caption(model.session.map { "Is this for \($0.topic)?" } ?? "Is this for your goal?")
                .lineLimit(1).truncationMode(.tail)
                .padding(.horizontal, 16)
            HStack(spacing: 8) {
                IslandButton(title: "Yes · +10 min", symbol: "checkmark", prominent: true) { answer(.dmWork) }
                IslandButton(title: "Take me back", symbol: "arrow.uturn.backward") { answer(.dmReturn) }
            }
        }
    }

    private func answer(_ command: IslandCommand) {
        if model.connected { model.send(command) } else { model.dmCheckin = nil }   // --demo
    }

    // MARK: - Rows below the notch

    @ViewBuilder private func row(_ row: IslandModel.Row, now: Date) -> some View {
        switch row {
        case .checkin:
            if let checkin = model.dmCheckin { checkinRows(checkin) }
        case .notice:
            HStack(spacing: 10) {
                caption("\(model.scheduled?.name ?? "Session") started")
                IslandButton(title: "Skip", symbol: "forward.end.fill") { skip() }
            }
        case .today:
            if let t = model.today { todayRow(t) }
        case .controls:
            controls(now: now)
        case .tracking:
            // The counter is opt-in; offer it where its absence is noticed.
            IslandButton(title: "Count Reels & Shorts", symbol: "plus.circle") { model.send(.enableTracking) }
        case .agents:
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(model.agent.active, id: \.key) { entry in
                        HStack(spacing: 4) {
                            AgentGlyph(name: entry.value.name)
                            Text(entry.value.name)
                            Text(entry.value.started, style: .timer).monospacedDigit()
                        }.font(.caption)
                    }
                }.padding(.horizontal, 16)
            }
        case .navigation:
            pageMenu()
        case .media:
            mediaRow(now: now)
        case .mediaEmpty:
            mediaEmptyRow()
        case .utilities:
            utilityRow()
        case .study:
            StudyPanel(store: model.study, showsDeadlines: Binding(get: { model.studyShowsDeadlines }, set: { model.studyShowsDeadlines = $0 }))
        case .clipboard:
            ClipboardView(history: model.clipboard)
        case .shelf:
            FileShelfView(store: model.fileShelf)
        case .sliders:
            slidersRow()
        case .toggles:
            togglesRow()
        case .next:
            if let n = model.nextSchedule { caption(Self.nextLine(n, now: now)).lineLimit(1) }
        }
    }

    /// Today at a glance as icon + number pairs: focus, caught, went back, short videos.
    private func todayRow(_ t: IslandSnapshot.Today) -> some View {
        HStack(spacing: 14) {
            stat("timer", Clock.minutes(t.focusMinutes), purple)
            stat("hand.raised.fill", "\(t.attempts)", .white.opacity(0.7))
            stat("arrow.uturn.backward", "\(t.redirects)", mint)
            if t.reels != nil || t.shorts != nil { stat("play.rectangle.on.rectangle.fill", "\((t.reels ?? 0) + (t.shorts ?? 0))", .white.opacity(0.7)) }
        }
        .help(Self.todayGlance(t))
    }

    private func stat(_ symbol: String, _ value: String, _ tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
            Text(value).font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(.white.opacity(0.85))
        }
    }

    /// "Today · 1h 12m focus · 3 attempts · 2 redirected · 48 reels · 6 shorts" (the phone's today totals).
    static func todayGlance(_ t: IslandSnapshot.Today) -> String {
        var parts = ["Today · \(Clock.minutes(t.focusMinutes)) focus",
                     "\(t.attempts) \(t.attempts == 1 ? "attempt" : "attempts")", "\(t.redirects) redirected"]
        if let r = t.reels { parts.append("\(r) \(r == 1 ? "reel" : "reels")") }
        if let s = t.shorts { parts.append("\(s) \(s == 1 ? "short" : "shorts")") }
        return parts.joined(separator: " · ")
    }

    static func nextLine(_ n: IslandSnapshot.NextSchedule, now: Date) -> String {
        let at = Date(ms: n.at)
        let when = Calendar.current.isDate(at, inSameDayAs: now)
            ? at.formatted(date: .omitted, time: .shortened)
            : at.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        return "Next · \(n.name) · \(when)"
    }

    private func skip() {
        if model.connected { model.send(.skipScheduled) } else { model.clearDemoSession() }   // --demo
    }

    @ViewBuilder private func controls(now: Date) -> some View {
        HStack(spacing: 8) {
            if model.previewMode {
                if let session = model.session {
                    caption(session.topic)
                    Spacer()
                    caption(Clock.countdown(ms: session.remainingMs(at: now)))
                    IslandButton(title: "End", symbol: "stop.fill") { model.clearDemoSession() }
                } else {
                    caption("Preview a focus session")
                    Spacer()
                    IslandButton(title: "Start demo", symbol: "play.fill") { model.demoScheduled() }
                }
            } else if let timer = model.localTimer {
                caption(timer.topic).lineLimit(1)
                caption(Clock.countdown(ms: timer.remainingMs(at: now)))
                IslandButton(title: "End timer", symbol: "stop.fill") { model.endLocalTimer() }
            } else if !model.connected {
                IslandButton(title: "New Mac timer", symbol: "timer") { model.composeSession() }
                caption("Chrome offline")
            } else if let s = model.session {
                // No pause: once started, a session runs until it ends (extend or end only).
                if model.canSkip(at: now) {
                    // Android's "Skip / End" on a scheduled start: allowed in Strict, but only just after it starts.
                    IslandButton(title: "Skip", symbol: "forward.end.fill") { skip() }
                }
                IslandButton(title: "5 min", symbol: "plus") { model.send(.extend) }
                    .disabled(s.plannedDurationMinutes + 5 > 480)
                // Strict: the extension opens its popup instead of ending (deliberate friction).
                IslandButton(title: s.mode == .strict ? "End…" : "End", symbol: "stop.fill") { model.send(.end) }
                    .help(s.mode == .strict ? "Strict sessions end from Chrome" : "End session")
            } else {
                IslandButton(title: "New session", symbol: "plus", prominent: true) { model.composeSession() }
                if let q = model.quickStart {
                IslandButton(title: "\(q.topic) · \(Int(q.minutes))m", symbol: "play.fill", prominent: true,
                             tint: q.mode == .strict ? strictOrange : purple) { model.send(.quickStart) }
                    .help("Start \(q.topic) · \(Int(q.minutes)) min · \(q.mode == .strict ? "Strict" : "Light")")
                }
            }
            // Statistics + Insights work without Chrome too (Mac screen time).
            if !model.previewMode {
                IslandButton(title: "Statistics", symbol: "chart.bar.fill") { model.openStats() }
            }
        }
        .padding(.horizontal, 16)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.8)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.7))
    }

    private func todayLine(_ scroll: Doomscroll, now: Date) -> String {
        "Today · \(scroll.count(scroll.todayVideos)) · \(Clock.elapsed(ms: scroll.todayMs(at: now.epochMs)))"
    }
}

private struct IslandButton: View {
    let title: String?
    let symbol: String
    var prominent = false
    var tint = Color(red: 0.61, green: 0.53, blue: 0.97)
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    init(title: String?, symbol: String, prominent: Bool = false, tint: Color = Color(red: 0.61, green: 0.53, blue: 0.97),
         action: @escaping () -> Void) {
        self.title = title; self.symbol = symbol; self.prominent = prominent; self.tint = tint; self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 10, weight: .bold))
                if let title { Text(title).lineLimit(1).truncationMode(.tail) }
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(enabled ? 1 : 0.4))
            .padding(.horizontal, title == nil ? 9 : 12).padding(.vertical, 6)
            .frame(maxWidth: title == nil ? 34 : nil)
            .background(Capsule().fill(prominent ? tint.opacity(hovering ? 0.75 : 0.55) : .white.opacity(hovering && enabled ? 0.2 : 0.11)))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Notch-style outline: flush with the top of the screen, small outward flares at the top corners
/// (so it blends into the bezel like the hardware notch), rounded bottom corners.
struct IslandShape: Shape {
    var topFlare: CGFloat
    var bottomRadius: CGFloat

    var animatableData: CGFloat {
        get { bottomRadius }
        set { bottomRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let f = topFlare, r = min(bottomRadius, rect.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX - f, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + f), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.maxY), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - r), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + f))
        p.addQuadCurve(to: CGPoint(x: rect.maxX + f, y: rect.minY), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

/// "+1" that pops out under the count, then drifts down and fades.
private struct PlusOne: View {
    let trigger: Int
    @State private var offset: CGFloat = 0
    @State private var opacity: Double = 0
    @State private var scale: CGFloat = 0.4

    var body: some View {
        Text("+1")
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(Capsule().fill(.black))
            .scaleEffect(scale)
            .opacity(opacity)
            .offset(y: offset)
            .onChange(of: trigger) { _, _ in play() }
    }

    private func play() {
        offset = -14; opacity = 0; scale = 0.4
        withAnimation(.spring(response: 0.26, dampingFraction: 0.55)) {
            offset = 26; opacity = 1; scale = 1.15
        }
        withAnimation(.easeOut(duration: 0.42).delay(0.71)) {
            offset = 36; opacity = 0; scale = 1
        }
    }
}
