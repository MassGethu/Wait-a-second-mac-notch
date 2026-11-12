import Foundation
import IslandCore
import Observation

/// What the island shows. Filled by snapshots from the Chrome extension (or by `--demo`).
@MainActor @Observable
final class IslandModel {
    var session: FocusSnapshot?
    var quickStart: IslandSnapshot.QuickStart?
    /// End of the Continue Anyway quiet period (epoch ms).
    var quietUntil: Int64?
    /// The extension's current scroll stretch (also kept during its 20 s grace period).
    private(set) var doomscroll: Doomscroll?
    /// The extension's opt-in Reels/Shorts counter is on (nil: unknown, e.g. an older extension).
    var trackingEnabled: Bool?
    /// A messaging check-in is due: the island opens on its own until it is answered or you leave DMs.
    var dmCheckin: IslandSnapshot.DmCheckin?
    /// The native-messaging host is connected (Chrome is running with the extension).
    var connected = false

    /// Briefly true after each "+1": the island expands to show today's total.
    var expanded = false
    /// The pointer is over the island: show the controls row.
    var hovered = false
    /// Changes on every new video so the view can replay the "+1" pop.
    var popCount = 0

    /// Set by `IslandPanelController` from the screen's notch.
    var notchWidth: CGFloat = 185
    var pillHeight: CGFloat = 32

    /// Sends a command to the extension; wired up by `AppDelegate`.
    var send: (IslandCommand) -> Void = { _ in }

    private var detector = PlusOneDetector()

    // MARK: Layout (shared by the view and the panel's hover area)

    static let wingPadding: CGFloat = 14
    static let controlsHeight: CGFloat = 40
    /// The check-in's question line plus its two buttons.
    static let checkinHeight: CGFloat = 66

    /// Offer the counter's switch on hover while it is off, so the island isn't silently empty on Reels/Shorts.
    var offersTracking: Bool { connected && trackingEnabled == false }

    /// The rows below the notch are open: on hover, and on their own for a check-in.
    var rowsShown: Bool { hovered || dmCheckin != nil }

    /// Height of the rows below the notch. A check-in replaces the controls until it's answered.
    var controlsAreaHeight: CGFloat {
        if dmCheckin != nil { return Self.checkinHeight }
        return Self.controlsHeight * (offersTracking ? 2 : 1)
    }

    /// The doomscroll view replaces the focus view while a Reels/Shorts viewer is on screen (Android).
    func scrolling(at now: Date) -> Doomscroll? {
        guard let d = doomscroll, d.isViewing(at: now.epochMs) else { return nil }
        return d
    }

    /// Something to show beside the notch. With nothing, the pill is just the notch (invisible on the bezel).
    var hasContent: Bool { doomscroll?.since != nil || session != nil || dmCheckin != nil }

    var wingWidth: CGFloat {
        if expanded || rowsShown { return 132 }
        return hasContent ? 96 : 0
    }

    var pillWidth: CGFloat {
        let wings = wingWidth > 0 ? 2 * (wingWidth + Self.wingPadding) : 0
        return notchWidth + wings
    }

    // MARK: Snapshots

    func apply(_ snapshot: IslandSnapshot) {
        session = snapshot.session
        quickStart = snapshot.quickStart
        quietUntil = snapshot.quietUntil
        trackingEnabled = snapshot.trackingEnabled
        dmCheckin = snapshot.dmCheckin
        setDoomscroll(snapshot.doomscroll)
    }

    func setDoomscroll(_ d: Doomscroll?) {
        doomscroll = d
        if detector.update(d, nowMs: Date().epochMs) { celebrate() }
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
