import IslandCore
import SwiftUI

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
    @State private var bounce: CGFloat = 1

    private let purple = Color(red: 0.46, green: 0.40, blue: 0.93)   // the extension's #7566ed

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let wing = model.wingWidth
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if wing > 0 {
                        left(now: now).frame(width: wing, alignment: .leading).padding(.leading, IslandModel.wingPadding)
                    }
                    Color.clear.frame(width: model.notchWidth)   // the camera sits here
                    if wing > 0 {
                        right(now: now).frame(width: wing, alignment: .trailing).padding(.trailing, IslandModel.wingPadding)
                    }
                }
                .frame(height: model.pillHeight)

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
                        ForEach(rows, id: \.self) { row in self.row(row, now: now).frame(height: row.height) }
                    }
                    .padding(.bottom, 4)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .background(
                IslandShape(topFlare: 6, bottomRadius: model.expanded || model.rowsShown(at: now) ? 20 : 12).fill(.black)
            )
            .overlay(alignment: .bottomLeading) { PlusOne(trigger: model.popCount).padding(.leading, IslandModel.wingPadding + 6) }
            .scaleEffect(bounce, anchor: .top)
            .onChange(of: model.popCount) { _, _ in pulse() }
            // A check-in asks for an answer: the same small bounce as it opens.
            .onChange(of: model.dmCheckin != nil) { _, due in if due { pulse() } }
            .animation(.spring(response: 0.36, dampingFraction: 0.72), value: model.expanded)
            .animation(.spring(response: 0.32, dampingFraction: 0.8), value: model.hovered)
            .animation(.spring(response: 0.36, dampingFraction: 0.75), value: model.dmCheckin)
            .animation(.spring(response: 0.36, dampingFraction: 0.8), value: model.hasContent)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    /// Android: grow to 1.06 in 110 ms, then overshoot back to 1.
    private func pulse() {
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
                Circle().fill(Color.orange).frame(width: 7, height: 7)
                label(i.siteName)
            }
        } else if let scroll = model.scrolling(at: now) {
            label(scroll.count(scroll.videos))
        } else if let s = model.session {
            HStack(spacing: 6) {
                Circle().fill(s.mode == .strict ? Color.orange : purple).frame(width: 7, height: 7)
                // During the Continue Anyway quiet period the goal gives way to its countdown.
                if let quiet = Quiet.label(until: model.quietUntil, nowMs: now.epochMs) {
                    label(quiet).opacity(0.75)
                } else {
                    label(s.topic).lineLimit(1).truncationMode(.tail)
                }
            }
        } else {
            label("Wait a Second").opacity(0.8)
        }
    }

    @ViewBuilder private func right(now: Date) -> some View {
        if let checkin = model.dmCheckin {
            label("\(checkin.minutes) min")
        } else if let i = model.showsIntervention(at: now) {
            label(i.resetting ? "Resetting…" : "Choose in Chrome").opacity(0.85)
        } else if let scroll = model.scrolling(at: now) {
            label(Clock.elapsed(ms: scroll.stretchMs(at: now.epochMs)))
        } else if let s = model.session {
            label(Clock.countdown(ms: s.remainingMs(at: now)))
        } else {
            HStack(spacing: 5) {
                Circle().fill(model.connected ? Color.green : Color.gray).frame(width: 6, height: 6)
                label(model.connected ? "Ready" : "Offline").opacity(0.8)
            }
        }
    }

    // MARK: - Messaging check-in (same choices as the in-page prompt; either one answers it)

    private func checkinRows(_ checkin: IslandSnapshot.DmCheckin) -> some View {
        VStack(spacing: 8) {
            caption(model.session.map { "\(checkin.minutes) min in messages. Is this for \($0.topic)?" }
                    ?? "\(checkin.minutes) min in messages. Is this for your goal?")
                .lineLimit(1).truncationMode(.tail)
                .padding(.horizontal, 16)
            HStack(spacing: 8) {
                IslandButton(title: "Yes, for work (+10 min)", symbol: "checkmark") { answer(.dmWork) }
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
                caption("\(model.scheduled?.name ?? "Your session") started on schedule")
                IslandButton(title: "Skip", symbol: "forward.end.fill") { skip() }
            }
        case .today:
            if let t = model.today { caption(Self.todayGlance(t)).lineLimit(1) }
        case .controls:
            controls(now: now)
        case .tracking:
            // The counter is opt-in; offer it where its absence is noticed.
            IslandButton(title: "Track Reels & Shorts", symbol: "chart.bar.fill") { model.send(.enableTracking) }
        case .next:
            if let n = model.nextSchedule { caption(Self.nextLine(n, now: now)).lineLimit(1) }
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
        return "Next · \(n.name) · \(when) · \(Int(n.minutes)) min \(n.mode == .strict ? "Strict" : "Light")"
    }

    private func skip() {
        if model.connected { model.send(.skipScheduled) } else { model.clearDemoSession() }   // --demo
    }

    @ViewBuilder private func controls(now: Date) -> some View {
        HStack(spacing: 8) {
            if !model.connected {
                caption("Open Chrome with Wait a Second to connect")
            } else if let s = model.session {
                // No pause: once started, a session runs until it ends (extend or end only).
                if model.canSkip(at: now) {
                    // Android's "Skip / End" on a scheduled start: allowed in Strict, but only just after it starts.
                    IslandButton(title: "Skip", symbol: "forward.end.fill") { skip() }
                }
                IslandButton(title: "+5 min", symbol: "plus") { model.send(.extend) }
                    .disabled(s.plannedDurationMinutes + 5 > 480)
                // Strict: the extension opens its popup instead of ending (deliberate friction).
                IslandButton(title: s.mode == .strict ? "End in Chrome…" : "End", symbol: "stop.fill") { model.send(.end) }
            } else if let q = model.quickStart {
                IslandButton(title: "Start \(q.topic) · \(Int(q.minutes)) min · \(q.mode == .strict ? "Strict" : "Light")",
                             symbol: "play.fill") { model.send(.quickStart) }
            } else {
                IslandButton(title: "Open Wait a Second", symbol: "arrow.up.forward.app") { model.send(.openPopup) }
            }
            // Statistics + Insights work without Chrome too (Mac screen time).
            IslandButton(title: "Stats", symbol: "chart.bar.xaxis") { model.openStats() }
        }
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
    let title: String
    let symbol: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .foregroundStyle(.white.opacity(enabled ? 1 : 0.4))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(.white.opacity(hovering && enabled ? 0.24 : 0.14)))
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
