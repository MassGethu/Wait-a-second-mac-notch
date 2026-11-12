import AppKit
import IslandCore
import Observation
import SwiftUI

/// Data for the Statistics + Insights window: the extension's 30-day counts (asked for over the bridge)
/// and this Mac's screen time (from `UsageRecorder`).
@MainActor @Observable
final class StatsModel {
    private(set) var stats: IslandStats?
    private(set) var combined: CombinedStats?
    private(set) var mac: [String: MacDay] = [:]
    private(set) var updated: Date?
    /// On every (re)connect, ask for fresh stats so the window never shows an empty browser section.
    var connected = false {
        didSet {
            if connected && !oldValue { send(.getStats) }
            if !connected { combined = nil }
        }
    }

    let days = Days()
    private let recorder: UsageRecorder
    private let send: (IslandCommand) -> Void

    init(recorder: UsageRecorder, send: @escaping (IslandCommand) -> Void) {
        self.recorder = recorder
        self.send = send
    }

    var today: String { days.key(Date()) }

    func refresh() {
        if connected { send(.getStats) }
        recompute()
    }

    func receiveCombined(_ stats: CombinedStats?) { combined = stats }

    func receive(_ stats: IslandStats) {
        self.stats = stats
        recorder.compact(focus: stats.focusRanges)
        recompute()
    }

    func recompute() {
        mac = recorder.days(focus: stats?.focusRanges ?? [])
        updated = Date()
    }

    func appName(_ id: String) -> String { recorder.name(id) }

    func icon(_ id: String) -> NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    var insights: [Insight] {
        let c = days.calendar.dateComponents([.hour, .minute], from: Date())
        return InsightEngine.build(InsightInput(today: today, minuteOfDay: c.hour! * 60 + c.minute!, stats: stats, mac: mac, days: days))
    }
}

/// The window itself. Opened from the island's Stats button and the menu-bar menu.
@MainActor
final class StatsWindowController {
    private let model: StatsModel
    private var window: NSWindow?

    init(model: StatsModel) { self.model = model }

    func show() {
        model.refresh()
        if window == nil {
            let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 760, height: 860),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Wait a Second"
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: StatsView(model: model))
            w.center()
            window = w
        }
        // An accessory app has no Dock icon; bring the window (and app) forward explicitly.
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Development aid (`--render-stats <folder>`): saves each tab, unscrolled, as a PNG.
    func render(to folder: URL) {
        for tab in StatsView.Tab.allCases where tab != .combined || model.combined != nil {
            let page = StatsPage(model: model, tab: tab).frame(width: 760).padding(.top, 24)
                .background(Color(red: 0.055, green: 0.063, blue: 0.125)).foregroundStyle(.white).environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: page)
            renderer.scale = 2
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { continue }
            try? png.write(to: folder.appending(path: "stats-\(tab.rawValue.lowercased()).png"))
        }
    }
}
