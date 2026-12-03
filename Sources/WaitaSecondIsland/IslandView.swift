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
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @FocusState private var navigationFocused: Bool
    @State private var bounce: CGFloat = 1

    private var reduceMotion: Bool { systemReduceMotion || model.reducedMotion }
    private var openingTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top))
    }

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
        let presentation = model.presentation(at: now)
        let navigationVisible = model.showsNavigation(at: now)
        let celebrating = presentation == .transient(.shortVideoCount)
        let width = model.pillWidth(at: now)
        let wingWidth = model.wingWidth(at: now)
        let offset = model.pillOffset(at: now)
        let hasNavigationButton = navigationVisible && (model.tab != .home || model.menuOpen || !model.homeHasDetailedLayout(at: now))
        let showsHeaderStatus = !hasNavigationButton || wingWidth + offset >= 100
        let rows = model.rows(at: now)
        return VStack(spacing: 0) {
                Button(action: model.toggleIsland) {
                    HStack(spacing: 0) {
                        if wingWidth > 0 {
                            headerLeading(now: now, navigationVisible: navigationVisible, presentation: presentation)
                                .frame(width: wingWidth - offset, alignment: .leading)
                                .padding(.leading, IslandModel.wingPadding)
                        }
                        Color.clear.frame(width: model.notchWidth)
                        if wingWidth > 0 {
                            Group {
                                if showsHeaderStatus {
                                    headerTrailing(now: now, navigationVisible: navigationVisible, presentation: presentation)
                                } else { Color.clear }
                            }
                                .frame(width: wingWidth + offset, alignment: .trailing)
                                .padding(.trailing, IslandModel.wingPadding)
                        }
                    }
                    .frame(height: model.pillHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(navigationVisible ? "Toggle island" : "Open island")
                .overlay(alignment: .trailing) {
                    if showsCompactLyrics(at: now) {
                        let previewVisible = model.compactLyrics(at: now) != nil
                            && CompactLyricsPreview.width(pillWidth: width, maximumWidth: model.maximumPillWidth) >= 100
                        Button {
                            if previewVisible {
                                model.musicLyrics.isVisible = false
                                return
                            }
                            model.toggleIsland()
                            model.tab = .home
                            model.musicLyrics.isVisible = true
                        } label: {
                            Image(systemName: previewVisible ? "quote.bubble.fill" : "quote.bubble")
                                .font(.system(size: 11, weight: .medium))
                                .frame(width: 20, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, IslandModel.wingPadding)
                        .accessibilityLabel(previewVisible ? "Hide lyrics" : "Show lyrics")
                        .help(previewVisible ? "Hide lyrics" : "Show lyrics")
                    }
                }

                .overlay(alignment: .trailing) {
                    if hasNavigationButton {
                        let onDashboard = model.tab == .home && !model.menuOpen
                        Button {
                            if onDashboard { model.menuOpen = true }
                            else { model.tab = .home }
                        } label: {
                            Image(systemName: onDashboard ? "square.grid.2x2" : "arrow.uturn.backward")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(width: 28, height: 24)
                                .background(.white.opacity(0.10), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, IslandModel.wingPadding + (showsHeaderStatus ? (model.battery == nil ? 19 : 58) : 0))
                        .accessibilityLabel(onDashboard ? "Open modules" : "Back to dashboard")
                        .help(onDashboard ? "Open modules" : "Back to dashboard")
                        .focusable()
                        .focused($navigationFocused)
                        .onChange(of: model.keyboardOpen, initial: true) { _, open in
                            navigationFocused = open
                        }
                    }
                }

                if celebrating, let scroll = model.scrolling(at: now) {
                    Text(todayLine(scroll, now: now))
                        .font(.system(size: 13, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(height: 26)
                        .transition(openingTransition)
                }
                if !rows.isEmpty {
                    let visibleHeight = model.visibleRowsHeight(at: now)
                    Group {
                        if visibleHeight < model.rowsHeight(at: now) {
                            ScrollView { widgetRows(rows, now: now) }.frame(height: visibleHeight)
                        } else {
                            widgetRows(rows, now: now)
                        }
                    }
                    .padding(.bottom, visibleHeight > 0 ? 4 : 0)
                    .transition(openingTransition)
                }
            }
            .frame(width: width)
            .background(
                IslandShape(topFlare: wingWidth == 0 ? 0 : 9,
                            bottomRadius: model.homeHasDetailedLayout(at: now) ? 30 : (!rows.isEmpty || celebrating ? 20 : 12))
                    .fill(.black)
            )
            .overlay(alignment: .bottomLeading) {
                if !reduceMotion {
                    PlusOne(trigger: model.popCount)
                        .padding(.leading, IslandModel.wingPadding + 6)
                        .opacity(celebrating ? 1 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .fileShelfDropTarget(store: model.fileShelf) {
                guard model.allowsInterruptions else { return }
                model.hovered = true
                model.tab = .shelf
            }
            .scaleEffect(reduceMotion ? 1 : bounce, anchor: .top)
            .onChange(of: model.popCount) { _, _ in if celebrating { pulse() } }
            .onChange(of: presentation) { _, next in
                if next == .transient(.checkin) { pulse() }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.90), value: width)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.92), value: rows)
            .animation(.easeOut(duration: 0.16), value: model.presentedHUD(at: now))
            .overlay(alignment: .topTrailing) {
                let previewWidth = CompactLyricsPreview.width(pillWidth: width, maximumWidth: model.maximumPillWidth)
                if previewWidth >= 100, let document = model.compactLyrics(at: now), let track = model.nowPlaying {
                    TimelineView(.animation(minimumInterval: 0.12)) { context in
                        let active = document.activeLine(at: track.elapsed(at: max(track.sampled, context.date)))
                        CompactLyricsPreview(document: document, active: active, accent: mint)
                    }
                        .frame(width: previewWidth)
                        .opacity(model.compactLyricsHovered ? 0.42 : 1)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: model.compactLyricsHovered)
                        .offset(x: previewWidth + CompactLyricsPreview.gap, y: CompactLyricsPreview.topInset)
                        .allowsHitTesting(false)
                }
            }
            .environment(\.colorScheme, .dark)
            .environment(\.islandReduceMotion, reduceMotion)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .offset(x: offset)
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.90), value: offset)
    }

    private func widgetRows(_ rows: [IslandModel.Row], now: Date) -> some View {
        VStack(spacing: 0) {
            ForEach(rows, id: \.self) { row in self.row(row, now: now).frame(height: model.height(for: row, at: now)) }
        }
    }

    @ViewBuilder private func headerLeading(now: Date, navigationVisible: Bool, presentation: IslandModel.Presentation) -> some View {
        if navigationVisible {
            Color.clear
        } else if presentation != .idle {
            left(now: now)
        } else {
            Circle().fill(mint.opacity(0.8)).frame(width: 5, height: 5)
        }
    }

    @ViewBuilder private func headerTrailing(now: Date, navigationVisible: Bool, presentation: IslandModel.Presentation) -> some View {
        if navigationVisible {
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
        } else if presentation != .idle {
            right(now: now)
        } else {
            Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)).foregroundStyle(.white.opacity(0.52))
        }
    }

    func showsCompactLyrics(at now: Date) -> Bool {
        model.allowsInterruptions && model.presentation(at: now) == .compact &&
            model.nowPlaying?.playing == true &&
            model.visibleSession == nil && model.scrolling(at: now) == nil &&
            model.showsIntervention(at: now) == nil && model.wingWidth(at: now) >= 42
    }

    /// Android: grow to 1.06 in 110 ms, then overshoot back to 1.
    private func pulse() {
        guard !reduceMotion else { return }
        withAnimation(.easeOut(duration: 0.11)) { bounce = 1.06 }
        withAnimation(.spring(response: 0.26, dampingFraction: 0.45).delay(0.11)) { bounce = 1 }
    }

    // MARK: - Wings

    @ViewBuilder private func left(now: Date) -> some View {
        if model.allowsInterruptions && model.dmCheckin != nil {
            HStack(spacing: 6) {
                Circle().fill(purple).frame(width: 7, height: 7)
                label("Messages")
            }
        } else if model.allowsInterruptions, let i = model.showsIntervention(at: now) {
            // The choice is made in Chrome's overlay (retyping never leaves the browser); this only mirrors it.
            HStack(spacing: 6) {
                Circle().fill(strictOrange).frame(width: 7, height: 7)
                label(i.siteName)
            }
        } else if let hud = model.presentedHUD(at: now) {
            hudLeft(hud)
        } else if let scroll = model.scrolling(at: now) {
            label(scroll.count(scroll.videos))
        } else if let run = model.agent.latest {
            HStack(spacing: 3) {
                if let track = model.nowPlaying, track.playing {
                    Artwork(image: model.artwork, sample: model.previewMode, size: 22, radius: 5)
                        .help("\(track.title) · \(track.artist)")
                        .accessibilityLabel("Playing \(track.title) by \(track.artist)")
                }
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
        if model.allowsInterruptions, let checkin = model.dmCheckin {
            label("\(checkin.minutes) min")
        } else if model.allowsInterruptions, let i = model.showsIntervention(at: now) {
            label(i.resetting ? "Resetting…" : "In Chrome").opacity(0.7)
        } else if let hud = model.presentedHUD(at: now) {
            hudRight(hud)
        } else if let scroll = model.scrolling(at: now) {
            label(Clock.elapsed(ms: scroll.stretchMs(at: now.epochMs)))
        } else if let run = model.agent.latest {
            label(Clock.elapsed(ms: Int64(max(0, now.timeIntervalSince(run.started)) * 1000)))
                .padding(.trailing, showsCompactLyrics(at: now) ? 22 : 0)
        } else if let s = model.visibleSession {
            label(Clock.countdown(ms: s.remainingMs(at: now)))
        } else if model.nowPlaying?.playing == true {
            mediaRight().padding(.trailing, showsCompactLyrics(at: now) ? 22 : 0)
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
        if model.connected { model.send(command) }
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
        case .focus:
            FocusPanel(model: model, now: now)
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
        case .media, .mediaEmpty:
            homeMediaRow(now: now)
        case .lyrics:
            if let track = model.nowPlaying {
                MusicLyricsView(lyrics: model.musicLyrics, track: track, accent: mint).id(track.key)
            }
        case .utilities:
            utilityRow(now: now)
        case .studyReminder:
            if let item = model.reminder {
                VStack(spacing: 6) {
                    Text(item.title).font(.headline).lineLimit(1)
                    HStack {
                        Button("View") { model.study.open(item); model.reminder = nil }
                        Button("In 15 minutes") { model.reminder = nil; Task { await model.study.reminders.snooze(item) } }
                        if let title = item.completionTitle {
                            Button(title) {
                                model.reminder = nil
                                Task { await model.study.complete(item) }
                            }
                        }
                    }
                }
            }
        case .study:
            StudyPanel(store: model.study, workspaces: model.workspaces, showsDeadlines: Binding(get: { model.studyShowsDeadlines }, set: { model.studyShowsDeadlines = $0 }))
        case .clipboard:
            ClipboardView(history: model.clipboard)
        case .shelf:
            FileShelfView(store: model.fileShelf)
        case .workspaces:
            WorkspaceView(workspaces: model.workspaces, study: model.study, tint: mint)
        case .workspaceReminder:
            if let workspace = model.workspaces.dueReminder {
                WorkspaceReminderView(workspace: workspace, workspaces: model.workspaces, tint: mint)
            }
        case .sliders:
            slidersRow()
        case .toggles:
            togglesRow()
        case .controlStatistics:
            controlStatisticsRow()
        }
    }

    private func skip() {
        if model.connected { model.send(.skipScheduled) }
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
