import AppKit
import Foundation
import IslandCore
import Observation

/// What the island shows. Filled by snapshots from the Chrome extension.
@MainActor @Observable
final class IslandModel {
    var reminder: AgendaItem?
    private var reminderTimeout: Task<Void, Never>?
    func displayReminder(_ item: AgendaItem) -> Bool {
        guard allowsInterruptions, hovered || NSApp.isActive, study.authenticated, hud == nil, dmCheckin == nil, !showsNotice(at: Date()),
              visibleSession == nil, scrolling(at: Date()) == nil, agent.latest == nil,
              nowPlaying?.playing != true, !menuOpen, !expanded,
              !NSApp.currentSystemPresentationOptions.contains(.fullScreen) else { return false }
        reminder = item
        reminderTimeout?.cancel()
        reminderTimeout = Task {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { reminder = nil }
        }
        return true
    }
    let study = StudyTracker()
    var studyShowsDeadlines = false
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
    let musicLyrics = MusicLyrics()
    var battery: BatteryState?
    var audioOutput = AudioOutput()
    var volume: Float { audioOutput.level ?? 0 }
    var muted: Bool { audioOutput.isMuted == true }
    var brightness: Float?
    var keepAwakeState: KeepAwakeController.State = .off
    var keepAwake: Bool { keepAwakeState.isOn }
    var keepAwakeBusy = false
    var keepAwakeError: String?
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
    enum Tab: String, CaseIterable, Hashable { case focus = "Focus", home = "Home", study = "Study", shelf = "Shelf", clipboard = "Clips", workspaces = "Workspaces", controls = "Controls" }
    var tab: Tab = .home { didSet { menuOpen = false } }
    var menuOpen = false
    let clipboard = IslandClipboard()
    let workspaces = ChromeWorkspaces()
    let agent = AgentActivity()
    let hydration = HydrationReminders()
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

    func canShowSystemLevel(at now: Date) -> Bool {
        guard allowsInterruptions, !hovered, !keyboardOpen, !pinnedHover,
              showsIntervention(at: now) == nil else { return false }
        switch presentation(at: now) {
        case .idle, .compact, .transient(.hud(.volume)), .transient(.hud(.brightness)): return true
        default: return false
        }
    }

    func updateAudioOutput(_ output: AudioOutput, showsFeedback: Bool) {
        let previous = audioOutput
        audioOutput = output
        guard showsFeedback, let routeID = previous.routeID, output.routeID == routeID,
              let level = output.level, let previousLevel = previous.level, canShowSystemLevel(at: .now) else { return }
        let muteChanged = previous.isMuted != nil && output.isMuted != nil && previous.isMuted != output.isMuted
        if abs(level - previousLevel) > 0.001 || muteChanged {
            flash(.volume(level, muted: output.isMuted == true))
        }
    }

    func updateBrightness(_ level: Float?, showsFeedback: Bool) {
        brightness = level
        if showsFeedback, let level, canShowSystemLevel(at: .now) { flash(.brightness(level)) }
    }

    /// Hover opens on what matters now: Focus while a session or scroll runs, else Media when something plays.
    func beginHover() {
        tab = visibleSession != nil || scrolling(at: Date()) != nil ? .focus : .home
        hovered = true
    }

    /// Set by `IslandPanelController` from the screen's notch.
    var notchWidth: CGFloat = 185
    var pillHeight: CGFloat = 32
    var maximumPillWidth: CGFloat = 1098
    var maximumPillHeight: CGFloat = 520
    var maximumRightOffset: CGFloat = 78
    var reducedMotion = false
    /// AppKit controls this when the display is in fullscreen or protected presentation.
    var presentationSuppressed = false
    var compactLyricsHovered = false
    var compactOnly = false
    var allowsInterruptions: Bool { !presentationSuppressed && !compactOnly }
    var keyboardOpen = false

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
        case checkin, notice, focus
        case workspaceReminder, workspaces
        case studyReminder, study, agents, navigation, media, mediaEmpty, lyrics, utilities, shelf, clipboard, sliders, toggles, controlStatistics
        var height: CGFloat {
            switch self {
            case .studyReminder: 62
            case .workspaceReminder: 68
            case .workspaces: 222
            case .study: 190
            case .agents: 30
            case .navigation: 106
            case .utilities: 53
            case .clipboard: 160
            case .shelf: 126
            case .media: 109
            case .mediaEmpty: 109
            case .lyrics: 170
            case .sliders: 88
            case .toggles: 150
            case .controlStatistics: 24
            case .checkin: IslandModel.checkinHeight
            case .notice: IslandModel.controlsHeight
            case .focus: 190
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

    enum Presentation: Equatable {
        enum Transient: Equatable {
            case checkin, scheduledStart, studyReminder, shortVideoCount
            case workspaceReminder
            case hud(HUD)
        }
        case idle, compact, expanded
        case transient(Transient)
        case panel(Tab)
        case special(Tab)
    }

    var canShowHydration: Bool { allowsInterruptions && dmCheckin == nil }

    func canShowWorkspaceReminder(at now: Date) -> Bool { !hovered && !hydration.isShowing && workspaceReminderFits(at: now) }

    private func workspaceReminderFits(at now: Date) -> Bool {
        allowsInterruptions && !keyboardOpen && visibleSession == nil && dmCheckin == nil &&
            reminder == nil && hud == nil && !showsNotice(at: now) && scrolling(at: now) == nil
    }

    /// Resolve the visible surface once for widget presentation and the panel's pointer geometry.
    /// Producers keep their activity state while a higher-priority presentation is visible.
    func presentation(at now: Date) -> Presentation {
        if !allowsInterruptions {
            return hasActivity(at: now) ? .compact : .idle
        }
        if dmCheckin != nil { return .transient(.checkin) }
        if reminder != nil, study.authenticated, !showsNotice(at: now), hud == nil, agent.latest == nil,
           visibleSession == nil, scrolling(at: now) == nil, nowPlaying?.playing != true {
            return .transient(.studyReminder)
        }
        if workspaces.dueReminder != nil, workspaceReminderFits(at: now) {
            return .transient(.workspaceReminder)
        }
        if hovered {
            if menuOpen { return .expanded }
            switch tab {
            case .home: return .expanded
            case .clipboard: return .special(tab)
            default: return .panel(tab)
            }
        }
        if showsNotice(at: now) { return .transient(.scheduledStart) }
        if showsIntervention(at: now) == nil, let hud { return .transient(.hud(hud)) }
        if expanded, scrolling(at: now) != nil { return .transient(.shortVideoCount) }
        return hasActivity(at: now) ? .compact : .idle
    }

    /// The rows below the notch for the resolved presentation.
    func rows(at now: Date) -> [Row] {
        switch presentation(at: now) {
        case .transient(.checkin): return [.checkin]
        case .transient(.studyReminder): return [.studyReminder]
        case .transient(.workspaceReminder): return [.workspaceReminder]
        case .transient(.scheduledStart): return [.notice]
        case .idle, .compact, .transient: return []
        case .expanded where menuOpen: return [.navigation]
        case .expanded, .panel, .special: break
        }
        var rows: [Row] = []
        switch tab {
        case .study: rows.append(.study)
        case .focus: rows.append(.focus)
        case .home:
            rows.append(nowPlaying == nil ? .mediaEmpty : .media)
            rows.append(.utilities)
            if nowPlaying != nil, musicLyrics.isVisible { rows.append(.lyrics) }
        case .clipboard:
            rows.append(.clipboard)
        case .workspaces:
            rows.append(.workspaces)
        case .shelf:
            rows.append(.shelf)
        case .controls:
            rows += [.sliders, .toggles]
            if battery != nil || (connected && today != nil) || visibleSession != nil { rows.append(.controlStatistics) }
        }
        if agent.latest != nil { rows.append(.agents) }
        return rows
    }

    func showsNavigation(at now: Date) -> Bool {
        switch presentation(at: now) {
        case .expanded, .panel, .special: true
        default: false
        }
    }

    func presentedHUD(at now: Date) -> HUD? {
        if case .transient(.hud(let hud)) = presentation(at: now) { return hud }
        return nil
    }

    /// Height of the rows below the notch.
    func height(for row: Row, at now: Date = .now) -> CGFloat {
        if row == .focus && pillWidth(at: now) < 620 { return 226 }
        if homeHasDetailedLayout(at: now) {
            switch row {
            case .media, .mediaEmpty: return 168
            case .utilities: return 54
            default: break
            }
        }
        return previewMode && row == .toggles ? 100 : row.height
    }

    func rowsHeight(at now: Date) -> CGFloat { rows(at: now).reduce(0) { $0 + height(for: $1, at: now) } }

    func visibleRowsHeight(at now: Date) -> CGFloat {
        let rows = rows(at: now)
        let total = rows.reduce(CGFloat.zero) { $0 + height(for: $1, at: now) }
        let limit = rows.contains(.lyrics) ? height(for: .media, at: now) + height(for: .utilities, at: now) + height(for: .lyrics, at: now) : 230
        return min(total, limit, max(0, maximumPillHeight - pillHeight - 4))
    }

    func surfaceHeight(at now: Date) -> CGFloat {
        if presentation(at: now) == .transient(.shortVideoCount) { return pillHeight + 26 }
        let rows = visibleRowsHeight(at: now)
        return pillHeight + rows + (rows > 0 ? 4 : 0)
    }

    /// The doomscroll view replaces the focus view while a Reels/Shorts viewer is on screen (Android).
    func scrolling(at now: Date) -> Doomscroll? {
        guard let d = doomscroll, d.isViewing(at: now.epochMs) else { return nil }
        return d
    }

    /// Something to show beside the notch. With nothing, the pill is just the notch (invisible on the bezel).
    private func hasActivity(at now: Date) -> Bool {
        !study.pending.isEmpty || agent.latest != nil || scrolling(at: now) != nil || visibleSession != nil || nowPlaying?.playing == true
    }

    /// Keep one source of sizing for SwiftUI and the AppKit hit region, including notchless displays.
    var pillWidth: CGFloat { pillWidth(at: Date()) }

    func pillWidth(at now: Date) -> CGFloat {
        min(preferredWidth(at: now), maximumPillWidth)
    }

    func pillOffset(at now: Date) -> CGFloat {
        guard showsNavigation(at: now) else { return 0 }
        let width = pillWidth(at: now)
        return min(maximumRightOffset, max(0, (maximumPillWidth - width) / 2), wingWidth(at: now))
    }

    func homeShowsStudyColumn(at now: Date) -> Bool { pillWidth(at: now) >= 420 }
    func homeHasDetailedLayout(at now: Date) -> Bool { tab == .home && pillWidth(at: now) >= 620 }

    private func preferredWidth(at now: Date) -> CGFloat {
        switch presentation(at: now) {
        case .expanded:
            return max(920, notchWidth + 236)
        case .panel(.focus):
            return max(760, notchWidth + 236)
        case .panel(.study), .panel(.workspaces), .special(.clipboard):
            return max(690, notchWidth + 236)
        case .panel, .special, .transient(.checkin), .transient(.studyReminder), .transient(.scheduledStart):
            return max(464, notchWidth + 236)
        case .transient(.workspaceReminder):
            return max(300, notchWidth + 152)
        case .transient(.hud(.volume)), .transient(.hud(.brightness)):
            return max(264, notchWidth + 244)
        case .transient:
            return max(250, notchWidth + 220)
        case .compact:
            if agent.latest != nil && scrolling(at: now) == nil {
                return max(140, notchWidth + (agent.active.count > 1 || nowPlaying?.playing == true ? 176 : 128))
            }
            if visibleSession == nil, scrolling(at: now) == nil, nowPlaying?.playing == true {
                return max(310, notchWidth + 246)
            }
            return max(250, notchWidth + 220)
        case .idle:
            return notchWidth > 0 ? notchWidth : 96
        }
    }

    var wingWidth: CGFloat { wingWidth(at: Date()) }
    func wingWidth(at now: Date) -> CGFloat { max(0, (pillWidth(at: now) - notchWidth) / 2 - Self.wingPadding) }

    func compactLyrics(at now: Date) -> LyricDocument? {
        guard presentation(at: now) == .compact, allowsInterruptions, musicLyrics.isVisible,
              let track = nowPlaying, track.playing, let lyrics = timedLyrics else { return nil }
        return lyrics
    }

    private var timedLyrics: LyricDocument? {
        guard let track = nowPlaying, let document = musicLyrics.entry(for: track.key)?.document,
              document.isTimed else { return nil }
        return document
    }

    var needsClock: Bool {
        !presentationSuppressed && (agent.latest != nil || visibleSession != nil || doomscroll?.since != nil ||
        intervention != nil || (nowPlaying?.playing == true &&
        ((hovered && tab == .home) || timedLyrics != nil)))
    }

    // MARK: Snapshots

    func apply(_ snapshot: IslandSnapshot) {
        if snapshot.session != nil {
            endLocalTimer()
            finishFocusRequest()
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
}
