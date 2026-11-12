import Foundation
import IslandCore
import Observation

/// What the island shows. Filled by snapshots from the Chrome extension (and by `--demo`).
@MainActor @Observable
final class IslandModel {
    var session: FocusSnapshot?
    var quickStart: IslandSnapshot.QuickStart?
    /// The native-messaging host is connected (Chrome is running with the extension).
    var connected = false

    /// A doomscroll stretch in progress (nil when no Reels/Shorts viewer is open). Demo-only for now.
    var scroll: ScrollStretch?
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

    struct ScrollStretch {
        var platformNoun: String          // "reels" / "shorts"
        var videos: Int
        var startedAt: Date               // demo only: time = now - startedAt
        var todayVideosBefore: Int
        var todayMsBefore: Int64
    }

    // MARK: Layout (shared by the view and the panel's hover area)

    static let wingPadding: CGFloat = 14
    static let controlsHeight: CGFloat = 40

    /// Something to show beside the notch. With nothing, the pill is just the notch (invisible on the bezel).
    var hasContent: Bool { scroll != nil || session != nil }

    var wingWidth: CGFloat {
        if expanded || hovered { return 132 }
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
    }

    // MARK: Doomscroll demo (real data arrives with the extension's doomscroll model)

    static let expandedSeconds = 2.6     // same as the Android island's EXPANDED_MS
    private var collapseTask: Task<Void, Never>?
    private var demoTask: Task<Void, Never>?

    func demoNextVideo() {
        if scroll == nil {
            // Entering the viewer counts the first video but is not a "+1" (Android rule).
            scroll = ScrollStretch(platformNoun: "reels", videos: 1, startedAt: Date(),
                                   todayVideosBefore: 47, todayMsBefore: 4_025_000)
            return
        }
        scroll?.videos += 1
        popCount += 1
        expanded = true
        collapseTask?.cancel()
        collapseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.expandedSeconds))
            guard !Task.isCancelled else { return }
            self?.expanded = false
        }
    }

    func startDemoScrolling() {
        demoTask?.cancel()
        demoTask = Task { [weak self] in
            self?.demoNextVideo()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(6))
                self?.demoNextVideo()
            }
        }
    }

    func stopDemoScrolling() {
        demoTask?.cancel()
        collapseTask?.cancel()
        expanded = false
        scroll = nil
    }
}
