import AppKit
import SwiftUI

/// A self-contained instrument for tuning the island while a real focus session keeps running.
@MainActor
enum IslandPreview {
    private static let records = [
        (title: "After the Rain", artist: "North Window", duration: 224.0),
        (title: "Night Ferry", artist: "North Window", duration: 187.0),
        (title: "Soft Signal", artist: "Daylight Arcade", duration: 258.0)
    ]

    static func prepare(_ model: IslandModel) {
        model.previewMode = true
        model.battery = BatteryState(percent: 84, charging: false, pluggedIn: false, minutesLeft: 319)
        model.audioOutput = AudioOutput(name: "Mac speakers", level: 0.62, isMuted: false, canSetVolume: true, canSetMute: true)
        model.brightness = 0.76
        model.wifiOn = true
        var index = 0
        func selectRecord(position: Double = 0, playing: Bool = true) {
            let record = records[index]
            model.nowPlaying = NowPlaying(source: .system, title: record.title, artist: record.artist,
                                          album: "Low Light", playing: playing, position: position,
                                          duration: record.duration, sampled: Date(), trackID: "preview-\(index)",
                                          artworkURL: nil)
        }
        selectRecord(position: 69)
        model.actions.media = { [weak model] command in
            guard let model, var track = model.nowPlaying else { return }
            let now = Date()
            switch command {
            case .previous, .next:
                if case .next = command { index = (index + 1) % records.count }
                else { index = (index + records.count - 1) % records.count }
                // Build directly here to keep the preview actions from retaining their model.
                let record = records[index]
                track.title = record.title
                track.artist = record.artist
                track.duration = record.duration
                track.trackID = "preview-\(index)"
                track.position = 0
            case .seek(let position): track.position = max(0, min(track.duration, position))
            case .toggle:
                track.position = track.elapsed(at: now)
                track.playing.toggle()
            }
            track.sampled = now
            model.nowPlaying = track
        }
        model.actions.setVolume = { [weak model] in model?.audioOutput.level = $0; model?.audioOutput.isMuted = false }
        model.actions.setBrightness = { [weak model] in model?.brightness = $0 }
        model.actions.toggleMute = { [weak model] in if let model { model.audioOutput.isMuted = !model.muted } }
        model.actions.toggleWiFi = { [weak model] in model?.wifiOn.toggle() }
        model.actions.toggleDarkMode = { [weak model] in model?.darkMode.toggle() }
        model.actions.toggleKeepAwake = { [weak model] in
            guard let model else { return }
            model.keepAwakeState = model.keepAwake ? .off : .on(until: Date.now.addingTimeInterval(30 * 60))
        }
        model.actions.startKeepAwake = { [weak model] duration in
            model?.keepAwakeState = .on(until: duration.seconds.map { Date.now.addingTimeInterval($0) })
        }
    }

    /// Render the production layout at Retina scale. No desktop pixels or private user activity are captured.
    static func export(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = IslandModel()
        prepare(model)
        let now = model.nowPlaying?.sampled ?? Date()
        func write(_ name: String) throws {
            let rowHeight = model.rowsHeight(at: now)
            let size = CGSize(width: model.pillWidth(at: now) + 2 * model.pillOffset(at: now) + 30,
                              height: model.pillHeight + rowHeight + 18)
            let view = IslandView(model: model).surface(now: now)
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let image = renderer.cgImage,
                  let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: folder.appendingPathComponent(name + ".png"), options: .atomic)
        }

        try write("playing")
        model.hovered = true
        for tab in IslandModel.Tab.allCases {
            model.tab = tab
            try write(tab.rawValue.lowercased())
        }
        model.tab = .home
        model.nowPlaying = nil
        try write("empty")
        model.hovered = false
        try write("idle")
    }
}
