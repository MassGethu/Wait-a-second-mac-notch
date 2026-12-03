import AppKit
import Foundation
import IslandCore
import Observation

/// What the island shows. Filled by snapshots from the Chrome extension (or by `--demo`).
@MainActor @Observable
final class IslandModel {
    var studyShowsDeadlines = false
    let study = StudyTracker()
    var session: FocusSnapshot?
    private(set) var localTimer: FocusSnapshot?
    private var timerExpiry: Task<Void, Never>?
    var visibleSession: FocusSnapshot? { session ?? localTimer }

    var requestBrowserFocus: (FocusDraft) -> Void = { _ in }
    private(set) var focusRequestPending = false
    private(set) var focusRequestMessage: String?
    private var focusRequestTimeout: Task<Void, Never>?

    func startFocus(_ draft: FocusDraft) {
        guard draft.isValid, focusPanelSession(at: .now) == nil, !focusRequestPending else { return }
        if connected {
            awaitBrowserFocus { requestBrowserFocus(draft) }
        } else {
            focusRequestMessage = nil
            session = nil // An expired Chrome snapshot can outlive the connection.
            startLocalTimer(topic: draft.cleanTopic, minutes: draft.minutes)
        }
    }

    func focusPanelSession(at now: Date) -> FocusSnapshot? {
        if let session, connected || session.remainingMs(at: now) > 0 { return session }
        return localTimer
    }

    func startQuickFocus() {
        guard quickStart != nil else { return }
        awaitBrowserFocus { send(.quickStart) }
    }

    private func awaitBrowserFocus(_ request: () -> Void) {
        guard connected, visibleSession == nil, !focusRequestPending else { return }
        focusRequestPending = true
        focusRequestMessage = nil
        focusRequestTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self?.finishFocusRequest(message: "Chrome hasn’t confirmed the start. Check the extension before retrying.")
        }
        request()
    }

    private func finishFocusRequest(message: String? = nil) {
        focusRequestTimeout?.cancel()
        focusRequestTimeout = nil
        focusRequestPending = false
        focusRequestMessage = message
    }

    func startLocalTimer(topic: String, minutes: Int) {
        guard session == nil, (1...480).contains(minutes) else { return }
        timerExpiry?.cancel()
        localTimer = FocusSnapshot(topic: topic, mode: .light, plannedDurationMinutes: Double(minutes), startTimestamp: Date().epochMs)
        timerExpiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(minutes * 60), clock: .continuous)
            if !Task.isCancelled { self?.endLocalTimer() }
        }
    }

    func endLocalTimer() {
        timerExpiry?.cancel()
        timerExpiry = nil
        localTimer = nil
    }

    var quickStart: IslandSnapshot.QuickStart?
    /// End of the Continue Anyway quiet period (epoch ms).
    var quietUntil: Int64?
    /// The extension's current scroll stretch (also kept during its 20 s grace period).
    private(set) var doomscroll: Doomscroll?
    /// The extension's opt-in Reels/Shorts counter is on (nil: unknown, e.g. an older extension).
    var trackingEnabled: Bool?
    /// A messaging check-in is due: the island opens on its own until it is answered or you leave DMs.
    var dmCheckin: IslandSnapshot.DmCheckin?
    var today: IslandSnapshot.Today?
    var nextSchedule: IslandSnapshot.NextSchedule?
    /// The session was started by a schedule (Skip is offered until `skipUntil`).
    var scheduled: IslandSnapshot.Scheduled?
    var intervention: IslandSnapshot.Intervention?
    /// While set, the "started by schedule" notice opens the island on its own.
    private(set) var noticeUntil: Date?
    /// The native-messaging host is connected (Chrome is running with the extension).
    var connected = false {
        didSet {
            if !connected && focusRequestPending { finishFocusRequest(message: "Chrome disconnected. You can start a Mac timer.") }
        }
    }

    /// Briefly true after each "+1": the island expands to show today's total.
    var expanded = false
    /// The pointer is over the island: show the controls row.
    var hovered = false { didSet { if !hovered { menuOpen = false } } }
    /// Changes on every new video so the view can replay the "+1" pop.
    var popCount = 0

    // MARK: System (Sapphire-style): filled by `SystemServices`

    var nowPlaying: NowPlaying?
    var artwork: NSImage?
    var battery: BatteryState?
    var volume: Float = 0
    var muted = false
    var brightness: Float?
    var keepAwake = false
    var wifiOn = false
    var darkMode = false
    var actions = SystemActions()
    /// A short system alert shown in the wings (volume, brightness, charging, low battery).
    private(set) var hud: HUD?

    enum HUD: Equatable {
        case agentDone(String), agentInput(String), unavailable(String)
        case volume(Float, muted: Bool), brightness(Float), charging(Int), onBattery(Int), lowBattery(Int), charged
    }

    /// The hover panel's pages.
    enum Tab: String, CaseIterable, Hashable { case focus = "Focus", home = "Home", study = "Study", shelf = "Shelf", clipboard = "Clips", controls = "Controls" }
    var tab: Tab = .home { didSet { menuOpen = false } }
    var menuOpen = false
    let clipboard = IslandClipboard()
    let agent = AgentActivity()
    var composeSession: () -> Void = {}
    let fileShelf = FileShelfStore()
    var toggleIsland: () -> Void = {}
    var previewMode = false
    /// Debug (`--hover <tab>`): keep the panel open whatever the pointer does.
    var pinnedHover = false

    private var hudTask: Task<Void, Never>?

    func flash(_ next: HUD, seconds: Double = 1.6) {
        hud = next
        hudTask?.cancel()
        hudTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.hud = nil
        }
    }

    /// Hover opens on what matters now: Focus while a session or scroll runs, else Media when something plays.
    func beginHover() {
        if visibleSession != nil || scrolling(at: Date()) != nil { tab = .focus }
        else if agent.latest == nil, hud == nil, nowPlaying?.playing != true, dmCheckin == nil, !study.pending.isEmpty { tab = .study }
        hovered = true
    }

    /// Set by `IslandPanelController` from the screen's notch.
    var notchWidth: CGFloat = 185
    var pillHeight: CGFloat = 32

    /// Sends a command to the extension; wired up by `AppDelegate`.
    var send: (IslandCommand) -> Void = { _ in }
    /// Opens the Statistics + Insights window; wired up by `AppDelegate`.
    var openStats: () -> Void = {}

    private var detector = PlusOneDetector()

    // MARK: Layout (shared by the view and the panel's hover area)

    static let wingPadding: CGFloat = 14
    nonisolated static let controlsHeight: CGFloat = 40
    /// The check-in's question line plus its two buttons.
    nonisolated static let checkinHeight: CGFloat = 66
    nonisolated static let lineHeight: CGFloat = 24
    static let noticeSeconds = 8.0

    /// One row below the notch. The view draws them in this order; the panel's hover area adds up their heights.
    enum Row: Hashable {
        case checkin, notice, today, controls, tracking, next
        case study, agents, navigation, media, mediaEmpty, utilities, shelf, clipboard, sliders, toggles
        var height: CGFloat {
            switch self {
            case .study: 190
            case .agents: 30
            case .navigation: 106
            case .utilities: 53
            case .clipboard: 150
            case .shelf: 126
            case .media: 109
            case .mediaEmpty: 109
            case .sliders: 58
            case .toggles: 100
            case .checkin: IslandModel.checkinHeight
            case .notice, .controls, .tracking: IslandModel.controlsHeight
            case .today, .next: IslandModel.lineHeight
            }
        }
    }

    /// Offer the counter's switch on hover while it is off, so the island isn't silently empty on Reels/Shorts.
    var offersTracking: Bool { connected && trackingEnabled == false }

    func showsNotice(at now: Date) -> Bool {
        guard let until = noticeUntil, let s = scheduled else { return false }
        return now < until && now.epochMs < s.skipUntil
    }

    func canSkip(at now: Date) -> Bool { session != nil && (scheduled.map { now.epochMs < $0.skipUntil } ?? false) }

    func showsIntervention(at now: Date) -> IslandSnapshot.Intervention? {
        guard let i = intervention, session != nil, now.epochMs < i.until else { return nil }
        return i
    }

    /// The rows below the notch right now. A check-in, then the scheduled-start notice, open on their own;
    /// everything else is for hover.
    func rows(at now: Date) -> [Row] {
        if dmCheckin != nil { return [.checkin] }
        if !hovered { return showsNotice(at: now) ? [.notice] : [] }
        if menuOpen { return [.navigation] }
        var rows: [Row] = []
        switch tab {
        case .study: rows.append(.study)
        case .focus:
            if connected, today != nil { rows.append(.today) }
            rows.append(.controls)
            if offersTracking { rows.append(.tracking) }
            if connected, session == nil, nextSchedule != nil { rows.append(.next) }
        case .home:
            rows += [nowPlaying == nil ? .mediaEmpty : .media, .utilities]
        case .clipboard:
            rows.append(.clipboard)
        case .shelf:
            rows.append(.shelf)
        case .controls:
            rows += [.sliders, .toggles]
        }
        if agent.latest != nil { rows.append(.agents) }
        return rows
    }

    /// The rows are open (on hover, or on their own).
    func rowsShown(at now: Date) -> Bool { !rows(at: now).isEmpty }

    /// Height of the rows below the notch.
    func height(for row: Row) -> CGFloat {
        previewMode && row == .toggles ? 50 : row.height
    }

    func rowsHeight(at now: Date) -> CGFloat { rows(at: now).reduce(0) { $0 + height(for: $1) } }

    /// The doomscroll view replaces the focus view while a Reels/Shorts viewer is on screen (Android).
    func scrolling(at now: Date) -> Doomscroll? {
        guard let d = doomscroll, d.isViewing(at: now.epochMs) else { return nil }
        return d
    }

    /// Something to show beside the notch. With nothing, the pill is just the notch (invisible on the bezel).
    var hasContent: Bool {
        !study.pending.isEmpty || agent.latest != nil || doomscroll?.since != nil || visibleSession != nil || dmCheckin != nil || hud != nil || nowPlaying?.playing == true
    }

    /// Keep one source of sizing for SwiftUI and the AppKit hit region, including notchless displays.
    var pillWidth: CGFloat {
        if hovered || dmCheckin != nil || noticeUntil != nil { return max(464, notchWidth + 236) }
        if agent.latest != nil && scrolling(at: Date()) == nil && !expanded && hud == nil { return max(140, notchWidth + (agent.active.count > 1 || nowPlaying?.playing == true ? 176 : 128)) }
        if !expanded, hud == nil, visibleSession == nil, doomscroll?.since == nil, nowPlaying?.playing == true {
            return max(110, notchWidth + 90)
        }
        switch hud {
        case .volume, .brightness: return max(264, notchWidth + 244)
        default: break
        }
        if expanded || hud != nil || hasContent { return max(250, notchWidth + 220) }
        return notchWidth > 0 ? notchWidth : 96
    }

    var wingWidth: CGFloat { max(0, (pillWidth - notchWidth) / 2 - Self.wingPadding) }

    var needsClock: Bool {
        agent.latest != nil || visibleSession != nil || doomscroll?.since != nil || intervention != nil ||
        (hovered && tab == .home && nowPlaying?.playing == true)
    }

    // MARK: Snapshots

    func apply(_ snapshot: IslandSnapshot) {
        if snapshot.session != nil {
            finishFocusRequest()
            endLocalTimer()
        }
        session = snapshot.session
        quickStart = snapshot.quickStart
        quietUntil = snapshot.quietUntil
        trackingEnabled = snapshot.trackingEnabled
        dmCheckin = snapshot.dmCheckin
        today = snapshot.today
        nextSchedule = snapshot.nextSchedule
        intervention = snapshot.intervention
        // A newly scheduled session: announce it once, with Skip, for a few seconds.
        if let s = snapshot.scheduled, s != scheduled, Date().epochMs < s.skipUntil { announce() }
        scheduled = snapshot.scheduled
        setDoomscroll(snapshot.doomscroll)
    }

    func setDoomscroll(_ d: Doomscroll?) {
        doomscroll = d
        if detector.update(d, nowMs: Date().epochMs) { celebrate() }
    }

    private var noticeTask: Task<Void, Never>?

    private func announce() {
        noticeUntil = Date().addingTimeInterval(Self.noticeSeconds)
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.noticeSeconds))
            guard !Task.isCancelled else { return }
            self?.noticeUntil = nil
        }
    }

    // MARK: "+1"

    static let expandedSeconds = 2.6     // same as the Android island's EXPANDED_MS
    private var collapseTask: Task<Void, Never>?

    private func celebrate() {
        popCount += 1
        expanded = true
        collapseTask?.cancel()
        collapseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.expandedSeconds))
            guard !Task.isCancelled else { return }
            self?.expanded = false
        }
    }

    // MARK: Demo (`--demo`): synthetic snapshots through the same path as real ones

    private var demoTask: Task<Void, Never>?

    func demoNextVideo() {
        let now = Date().epochMs
        if var d = doomscroll, d.isViewing(at: now), d.stretchId.hasPrefix("demo") {
            let live = now - (d.since ?? now)
            d.viewerMs += live; d.todayViewerMs += live; d.since = now
            d.videos += 1; d.todayVideos += 1
            setDoomscroll(d)
        } else {
            setDoomscroll(Doomscroll(platform: .reels, stretchId: "demo-\(now)", videos: 1, viewerMs: 0, since: now,
                                     todayVideos: 48, todayViewerMs: 4_025_000))
        }
    }

    func startDemoScrolling() {
        demoTask?.cancel()
        demoTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.demoNextVideo()
                // Keep confirming the viewer like the extension's 5 s heartbeat.
                try? await Task.sleep(for: .seconds(6))
            }
        }
    }

    /// Shows a scheduled-start notice locally (Skip only clears it).
    func demoScheduled() {
        let now = Date().epochMs
        session = FocusSnapshot(topic: "Deep Work", mode: .strict, plannedDurationMinutes: 60, startTimestamp: now)
        today = .init(focusMinutes: 72, attempts: 3, redirects: 2, reels: 48, shorts: 6)
        let s = IslandSnapshot.Scheduled(name: "Deep Work", skipUntil: now + 5 * 60_000)
        scheduled = s
        announce()
    }

    func clearDemoSession() {
        session = nil; scheduled = nil; noticeUntil = nil
    }

    /// Shows a check-in locally; its buttons only clear it (no extension involved).
    func demoCheckin() {
        dmCheckin = dmCheckin == nil ? .init(minutes: 10) : nil
    }

    func stopDemoScrolling() {
        demoTask?.cancel()
        collapseTask?.cancel()
        expanded = false
        setDoomscroll(nil)
    }
}
