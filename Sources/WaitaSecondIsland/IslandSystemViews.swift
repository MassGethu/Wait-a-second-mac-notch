import AppKit
import IslandCore
import SwiftUI

// The island's system surfaces (Sapphire-style): HUD wings, now playing, sliders and toggles.

private let purple = Color(red: 0.61, green: 0.53, blue: 0.97)
private let mint = Color(red: 0.49, green: 0.85, blue: 0.75)
private let amber = Color(red: 0.95, green: 0.63, blue: 0.37)
private let alertRed = Color(red: 1.0, green: 0.42, blue: 0.42)
private let sunYellow = Color(red: 1.0, green: 0.85, blue: 0.4)
private let wifiBlue = Color(red: 0.4, green: 0.7, blue: 1.0)

extension IslandModel.HUD {
    var symbol: String {
        switch self {
        case .volume(let level, let muted):
            if muted || level == 0 { return "speaker.slash.fill" }
            return level < 0.34 ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        case .brightness(let level): return level < 0.5 ? "sun.min.fill" : "sun.max.fill"
        case .charging: return "bolt.fill"
        case .onBattery(let p): return Self.batterySymbol(p)
        case .lowBattery: return "battery.25percent"
        case .unavailable: return "nosign"
        case .agentInput: return "bubble.left.fill"
        case .agentDone: return "checkmark.circle.fill"
        case .charged: return "battery.100percent.bolt"
        }
    }

    var title: String {
        switch self {
        case .volume(_, let muted): return muted ? "Muted" : "Volume"
        case .brightness: return "Brightness"
        case .charging: return "Charging"
        case .onBattery: return "On battery"
        case .lowBattery: return "Low battery"
        case .unavailable(let control): return control
        case .agentInput(let name), .agentDone(let name): return name
        case .charged: return "Charged"
        }
    }

    var tint: Color {
        switch self {
        case .volume: return .white
        case .brightness: return sunYellow
        case .charging, .charged, .agentDone: return mint
        case .onBattery: return .white
        case .unavailable: return .secondary
        case .agentInput: return sunYellow
        case .lowBattery: return alertRed
        }
    }

    static func batterySymbol(_ percent: Int) -> String {
        switch percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}

extension IslandModel.Tab {
    var symbol: String {
        switch self {
        case .study: "checklist"
        case .focus: "hourglass"
        case .home: "house"
        case .shelf: "tray"
        case .workspaces: "macwindow.on.rectangle"
        case .clipboard: "document.on.clipboard"
        case .controls: "switch.2"
        }
    }
}

extension IslandView {
    // MARK: Wings

    func hudLeft(_ hud: IslandModel.HUD) -> some View {
        HStack(spacing: 6) {
            Image(systemName: hud.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(hud.tint)
                .contentTransition(.symbolEffect(.replace))
            systemLabel(hud.title)
        }
    }

    @ViewBuilder func hudRight(_ hud: IslandModel.HUD) -> some View {
        switch hud {
        case .volume(let level, let muted):
            LevelBar(level: muted ? 0 : level, tint: .white)
        case .brightness(let level):
            LevelBar(level: level, tint: sunYellow)
        case .charging(let p), .onBattery(let p), .lowBattery(let p):
            HStack(spacing: 5) {
                systemLabel("\(p)%")
                BatteryGlyph(percent: p, charging: hud == .charging(p), tint: hud.tint)
            }
        case .unavailable: systemLabel("Unavailable")
        case .agentInput: systemLabel("Needs input")
        case .agentDone: systemLabel("Finished")
        case .charged:
            HStack(spacing: 5) {
                systemLabel("100%")
                BatteryGlyph(percent: 100, charging: false, tint: mint)
            }
        }
    }

    func mediaLeft(_ np: NowPlaying) -> some View {
        HStack(spacing: 7) {
            Artwork(image: model.artwork, sample: model.previewMode, size: 22, radius: 5)
            Text(np.title)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
            .help("\(np.title) · \(np.artist)")
            .accessibilityLabel("Playing \(np.title) by \(np.artist)")
    }

    func mediaRight() -> some View {
        Equalizer(playing: model.nowPlaying?.playing == true, tint: mint)
            .help("Decorative playback animation")
            .accessibilityHidden(true)
    }

    // MARK: Rows

    func pageMenu() -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 2), spacing: 4) {
            ForEach(IslandModel.Tab.allCases.filter { $0 != .home }, id: \.self) { page in
                Button {
                    model.tab = page
                    if page == .workspaces { model.workspaces.requestKeyboard() }
                } label: {
                    HStack {
                        Label(page.rawValue, systemImage: page.symbol)
                        Spacer()
                        if page == model.tab { Image(systemName: "checkmark") }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(.white.opacity(page == model.tab ? 0.14 : 0.06), in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(page == model.tab ? .isSelected : [])
            }
        }.padding(.horizontal, 16)
    }

    @ViewBuilder func mediaRow(now: Date, compact: Bool) -> some View {
        if let track = model.nowPlaying {
            Group {
                if compact {
                    VStack(spacing: 4) {
                        HStack(spacing: 8) {
                            Artwork(image: model.artwork, sample: model.previewMode, size: 46, radius: 8)
                            trackTitle(track, size: 15).frame(maxWidth: .infinity, alignment: .leading)
                            lyricsButton(iconOnly: true)
                        }
                        HStack(spacing: 6) {
                            transport(track)
                            playbackScrubber(track, now: now)
                        }
                    }
                } else {
                    HStack(spacing: 14) {
                        Artwork(image: model.artwork, sample: model.previewMode, size: 78, radius: 11)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 5) {
                                Image(systemName: "waveform").font(.system(size: 9, weight: .semibold))
                                Text(model.previewMode ? "Sample record" : track.source.rawValue)
                                Spacer(minLength: 4)
                                lyricsButton(iconOnly: false)
                            }
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(mint)
                            HStack(spacing: 6) {
                                trackTitle(track, size: 19)
                                Spacer(minLength: 2)
                                transport(track)
                            }
                            playbackScrubber(track, now: now)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 100)
            .background(playerBackground)
        }
    }

    func homePlayer(now: Date) -> some View {
        let roomy = model.pillWidth(at: now) >= 750
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Label("Now Playing", systemImage: "waveform")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(amber)
                Spacer(minLength: 0)
                if let track = model.nowPlaying, track.playing { mediaRight() }
                if model.nowPlaying != nil { lyricsButton(iconOnly: false) }
            }
            HStack(spacing: 12) {
                Artwork(image: model.artwork, sample: model.previewMode && model.nowPlaying != nil, size: roomy ? 82 : 64, radius: 12)
                VStack(alignment: .leading, spacing: 3) {
                    if let track = model.nowPlaying {
                        trackTitle(track, size: roomy ? 25 : 19)
                        HStack(spacing: 8) {
                            transport(track)
                            if roomy {
                                Text(model.previewMode ? "Sample record" : track.source.rawValue)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(amber.opacity(0.88)).lineLimit(1)
                            }
                        }
                    } else {
                        Text("Nothing playing").font(.system(size: 24, weight: .semibold)).lineLimit(2)
                        Text("Play audio in Music or Spotify.")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                        openMusicButton().padding(.top, 5)
                    }
                }
                Spacer(minLength: 0)
            }
            if let track = model.nowPlaying {
                playbackScrubber(track, now: now)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .frame(height: 160)
        .background {
            RoundedRectangle(cornerRadius: 21).fill(
                LinearGradient(colors: [Color(red: 0.22, green: 0.13, blue: 0.12),
                            Color(red: 0.10, green: 0.08, blue: 0.09), Color(white: 0.075)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
            )
        }
        .overlay { RoundedRectangle(cornerRadius: 21).strokeBorder(.white.opacity(0.09)).allowsHitTesting(false) }
    }

    private func trackTitle(_ track: NowPlaying, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(track.title).font(.system(size: size, weight: .semibold)).lineLimit(1)
            Text(track.artist.isEmpty ? track.album : track.artist)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.66))
                .lineLimit(1)
        }
    }

    private func lyricsButton(iconOnly: Bool) -> some View {
        Button { model.musicLyrics.isVisible.toggle() } label: {
            HStack(spacing: 4) {
                Image(systemName: "quote.bubble")
                if !iconOnly { Text("Lyrics") }
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(model.musicLyrics.isVisible ? mint : .white.opacity(0.75))
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(.white.opacity(model.musicLyrics.isVisible ? 0.14 : 0.07), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.musicLyrics.isVisible ? "Hide lyrics" : "Show lyrics")
        .accessibilityAddTraits(model.musicLyrics.isVisible ? .isSelected : [])
    }

    private func transport(_ track: NowPlaying) -> some View {
        HStack(spacing: 1) {
            MediaButton(symbol: "backward.fill", size: 11) { model.actions.media(.previous) }
            MediaButton(symbol: track.playing ? "pause.fill" : "play.fill", size: 16) { model.actions.media(.toggle) }
            MediaButton(symbol: "forward.fill", size: 11) { model.actions.media(.next) }
        }
    }

    private func playbackScrubber(_ track: NowPlaying, now: Date) -> some View {
        Scrubber(np: track, now: now, canSeek: model.previewMode || track.source != .system) {
            model.actions.media(.seek($0))
        }
    }

    private var playerBackground: some View {
        RoundedRectangle(cornerRadius: 17, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.14, blue: 0.14),
                                          Color(red: 0.09, green: 0.095, blue: 0.105)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.07)) }
    }

    func mediaEmptyRow(compact: Bool) -> some View {
        HStack(spacing: 13) {
            Image(systemName: "music.note")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.white.opacity(0.70))
                .frame(width: compact ? 46 : 56, height: compact ? 46 : 56)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 4) {
                Text("Nothing playing").font(.system(size: 16, weight: .semibold))
                Text("Play audio in Music or Spotify.").font(.system(size: 12)).foregroundStyle(.secondary)
                if compact { openMusicButton() }
            }
            Spacer(minLength: 0)
            if !compact { openMusicButton() }
        }
        .padding(.horizontal, 14)
        .frame(height: 100)
        .frame(maxWidth: .infinity)
        .background(playerBackground)
    }

    @ViewBuilder private func openMusicButton() -> some View {
        if let music = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
            Button("Open Music") { NSWorkspace.shared.open(music) }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
    }

    func slidersRow() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(model.audioOutput.name ?? "Audio output")
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
            volumeSlider()
            HStack(spacing: 8) {
                SliderLine(symbol: "sun.max.fill", title: "Built-in brightness", value: model.brightness,
                           tint: sunYellow, adjustable: model.brightness != nil) { model.actions.setBrightness($0) }
                if model.brightness == nil,
                   let settings = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
                    Button("System Settings") { NSWorkspace.shared.open(settings) }
                        .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    func volumeSlider() -> some View {
        let audio = model.audioOutput
        return SliderLine(symbol: model.muted || model.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                          title: "Volume", value: model.muted ? audio.level.map { _ in 0 } : audio.level,
                          tint: .white, adjustable: audio.canSetVolume,
                          tapSymbol: audio.canSetMute ? model.actions.toggleMute : nil,
                          symbolActionTitle: model.muted ? "Unmute" : "Mute") { model.actions.setVolume($0) }
    }

    func togglesRow() -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        return VStack(spacing: 8) {
            keepAwakeRow()
            LazyVGrid(columns: columns, spacing: 8) {
                ToggleTile(symbol: model.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", title: soundTitle,
                           on: model.audioOutput.isMuted == false, tint: .white) { model.actions.toggleMute() }
                    .disabled(!model.audioOutput.canSetMute)
                    .opacity(model.audioOutput.canSetMute ? 1 : 0.55)
                ToggleTile(symbol: model.darkMode ? "moon.fill" : "sun.max.fill", title: "Dark mode", on: model.darkMode, tint: purple) {
                    model.actions.toggleDarkMode()
                }
                ToggleTile(symbol: "wifi", title: "Wi-Fi", on: model.wifiOn, tint: wifiBlue) { model.actions.toggleWiFi() }
                if !model.previewMode {
                    ToggleTile(symbol: "lock.fill", title: "Lock", on: false, tint: .white) { model.actions.lock() }
                    ToggleTile(symbol: "display", title: "Screen off", on: false, tint: .white) { model.actions.sleepDisplay() }
                    ToggleTile(symbol: "rectangle.dashed", title: "Screenshot", on: false, tint: .white) { model.actions.screenshot() }
                    ToggleTile(symbol: "chart.bar.fill", title: "Statistics", on: false, tint: .white) { model.openStats() }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var soundTitle: String {
        switch model.audioOutput.isMuted {
        case true?: "Muted"
        case false?: "Sound"
        case nil: "Mute unavailable"
        }
    }

    private func keepAwakeRow() -> some View {
        HStack(spacing: 8) {
            Image(systemName: "cup.and.saucer.fill")
                .foregroundStyle(model.keepAwake ? amber : Color.white.opacity(0.64))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Keep awake").fontWeight(.semibold)
                if model.keepAwakeBusy {
                    Text("Waiting for administrator approval…")
                } else if let error = model.keepAwakeError {
                    Text(error).foregroundStyle(.orange)
                } else {
                    switch model.keepAwakeState {
                    case .on(let until):
                        if let until { Text("Until \(until.formatted(date: .omitted, time: .shortened))") }
                        else { Text("On until off or restart") }
                    case .unavailable: Text("Couldn’t verify")
                    case .off: Text("Off · includes closed lid")
                    }
                }
            }
            .lineLimit(1)
            .font(.system(size: 11))
            Spacer(minLength: 4)
            Button(model.keepAwake ? "Turn off" : "30 min", action: model.actions.toggleKeepAwake)
                .controlSize(.small)
                .accessibilityLabel(model.keepAwake ? "Turn off Keep awake" : "Keep awake for 30 minutes")
                .disabled(model.keepAwakeBusy)
            Menu {
                ForEach(KeepAwakeDuration.allCases) { duration in
                    Button(duration.title) { model.actions.startKeepAwake(duration) }
                }
            } label: {
                Image(systemName: "clock")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Choose Keep awake duration")
            .disabled(model.keepAwakeBusy)
        }
        .padding(.horizontal, 10)
        .frame(height: 39)
        .help("Keeps background work running with the lid closed. Requires administrator approval. Uses more battery and can increase heat. Restores your original sleep setting at expiry or restart; quitting the app keeps the timer running.")
        .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 9))
    }

    func controlStatisticsRow() -> some View {
        HStack(spacing: 12) {
            if let battery = model.battery {
                Label("\(battery.percent)%", systemImage: battery.charging ? "battery.100percent.bolt" : IslandModel.HUD.batterySymbol(battery.percent))
                    .accessibilityLabel("Battery \(battery.percent) percent")
            }
            if let today = model.today, model.connected {
                Label("\(Clock.minutes(today.focusMinutes)) focus today", systemImage: "timer")
                if let shorts = today.shorts, let reels = today.reels {
                    Label("\(reels) reels · \(shorts) shorts", systemImage: "play.rectangle")
                }
            } else if model.visibleSession != nil {
                Label("Focus running", systemImage: "timer")
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 11, weight: .medium).monospacedDigit())
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.horizontal, 16)
    }

    func systemLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.8)
    }
}

// MARK: - Pieces

struct LevelBar: View {
    @Environment(\.islandReduceMotion) private var reduceMotion
    var level: Float
    var tint: Color

    var body: some View {
        let clamped = CGFloat(level.isFinite ? min(max(level, 0), 1) : 0)
        HStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule().fill(tint).frame(width: geo.size.width * clamped)
                }
            }
            .frame(maxWidth: 72)
            .frame(height: 6)
            Text("\(Int((clamped * 100).rounded()))%")
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                .frame(minWidth: 26, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.9), value: level)
    }
}

struct BatteryGlyph: View {
    var percent: Int
    var charging: Bool
    var tint: Color

    var body: some View {
        Image(systemName: charging ? "battery.100percent.bolt" : IslandModel.HUD.batterySymbol(percent))
            .font(.system(size: 13))
            .foregroundStyle(tint)
    }
}

struct Artwork: View {
    @Environment(\.islandReduceMotion) private var reduceMotion
    var image: NSImage?
    var sample = false
    var size: CGFloat
    var radius: CGFloat

    var body: some View {
        ZStack {
            if sample {
                DuskSleeve()
            } else {
                ZStack {
                    LinearGradient(colors: [purple.opacity(0.9), mint.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.45, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                    .id(ObjectIdentifier(image))
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.20), value: image)
    }
}

/// A decorative playback indicator generated independently of the audio signal.
struct Equalizer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.islandReduceMotion) private var islandReduceMotion
    var playing: Bool
    var tint: Color

    var body: some View {
        let animationEnabled = playing && !reduceMotion && !islandReduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !animationEnabled)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<4, id: \.self) { i in
                    let phase = sin(t * (5.5 + Double(i) * 1.7) + Double(i) * 1.3)
                    Capsule().fill(tint).frame(width: 3, height: animationEnabled ? 5 + 9 * CGFloat((phase + 1) / 2) : 3)
                }
            }
            .frame(height: 16)
        }
    }
}

struct Scrubber: View {
    let np: NowPlaying
    let now: Date
    let canSeek: Bool
    let seek: (Double) -> Void

    var body: some View {
        let elapsed = np.elapsed(at: now)
        let fraction = np.duration > 0 ? elapsed / np.duration : 0
        HStack(spacing: 6) {
            Text(Self.time(elapsed)).frame(width: 34, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule().fill(.white.opacity(0.9)).frame(width: max(3, geo.size.width * fraction))
                }
                .frame(height: 4)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { value in
                    guard canSeek, np.duration > 0, geo.size.width > 0 else { return }
                    seek(np.duration * min(max(value.location.x / geo.size.width, 0), 1))
                })
            }
            .frame(height: 18)
            .accessibilityElement()
            .accessibilityLabel("Playback position")
            .accessibilityValue(Self.time(elapsed))
            .accessibilityHint(canSeek ? "" : "Seeking is unavailable for this playback source.")
            .accessibilityAdjustableAction { direction in
                guard canSeek, np.duration > 0 else { return }
                seek(min(np.duration, max(0, elapsed + (direction == .increment ? 10 : -10))))
            }
            Text("-" + Self.time(max(np.duration - elapsed, 0))).frame(width: 38, alignment: .trailing)
        }
        .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
        .foregroundStyle(.white.opacity(0.55))
    }

    static func time(_ seconds: Double) -> String {
        let t = seconds.isFinite ? Int(min(max(0, seconds), 86_400_000)) : 0
        return String(format: "%d:%02d", t / 60, t % 60)
    }
}

struct MediaButton: View {
    private var title: String {
        switch symbol {
        case "backward.fill": "Previous track"
        case "forward.fill": "Next track"
        case "pause.fill": "Pause"
        default: "Play"
        }
    }
    let symbol: String
    let size: CGFloat
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size + 18, height: size + 12)
                .background(Circle().fill(.white.opacity(hover ? 0.2 : size >= 16 ? 0.11 : 0)))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel(title)
        .help(title)
    }
}

struct SliderLine: View {
    let symbol: String
    let title: String
    let value: Float?
    let tint: Color
    let adjustable: Bool
    var tapSymbol: (() -> Void)? = nil
    var symbolActionTitle = "Toggle mute"
    let set: (Float) -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let tapSymbol {
                Button(action: tapSymbol) { icon }
                    .buttonStyle(.plain)
                    .accessibilityLabel(symbolActionTitle)
            } else {
                icon.accessibilityHidden(true)
            }
            if let value {
                Slider(value: Binding(get: { Double(value) }, set: { set(Float($0)) }), in: 0...1)
                    .tint(tint)
                    .controlSize(.small)
                    .accessibilityLabel(title)
                    .disabled(!adjustable)
                Text(adjustable ? "\(Int((value * 100).rounded()))%" : "\(Int((value * 100).rounded()))% fixed")
                    .monospacedDigit()
                    .frame(minWidth: 32, alignment: .trailing)
                    .accessibilityHidden(true)
            } else {
                Text("\(title) unavailable")
                Spacer(minLength: 0)
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .frame(height: 24)
    }

    private var icon: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.85))
            .frame(width: 20)
    }
}

struct ToggleTile: View {
    let symbol: String
    let title: String
    let on: Bool
    let tint: Color
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(on ? Color.black : Color.white.opacity(0.9))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(on ? tint : Color.white.opacity(hover ? 0.2 : 0.12)))
                Text(title)
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
