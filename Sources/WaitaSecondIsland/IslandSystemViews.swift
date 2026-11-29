import AppKit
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
        Artwork(image: model.artwork, sample: model.previewMode, size: 20, radius: 5)
            .help("\(np.title) · \(np.artist)")
            .accessibilityLabel("Playing \(np.title) by \(np.artist)")
    }

    func mediaRight() -> some View {
        Equalizer(playing: model.nowPlaying?.playing == true, tint: mint)
    }

    // MARK: Rows

    func pageMenu() -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 2), spacing: 4) {
            ForEach(IslandModel.Tab.allCases, id: \.self) { page in
                Button { model.tab = page } label: {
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

    func mediaRow(now: Date) -> some View {
        Group {
            if let np = model.nowPlaying {
                HStack(spacing: 14) {
                    Artwork(image: model.artwork, sample: model.previewMode, size: 78, radius: 11)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            Image(systemName: "waveform").font(.system(size: 9, weight: .semibold))
                            Text(model.previewMode ? "Sample record" : np.source.rawValue)
                        }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(mint)
                        HStack(spacing: 6) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(np.title)
                                    .font(.system(size: 19, weight: .semibold))
                                    .lineLimit(1)
                                Text(np.artist.isEmpty ? np.album : np.artist)
                                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.66))
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 2)
                            HStack(spacing: 1) {
                                MediaButton(symbol: "backward.fill", size: 11) { model.actions.media(.previous) }
                                MediaButton(symbol: np.playing ? "pause.fill" : "play.fill", size: 16) { model.actions.media(.toggle) }
                                MediaButton(symbol: "forward.fill", size: 11) { model.actions.media(.next) }
                            }
                        }
                        Scrubber(np: np, now: now) { model.actions.media(.seek($0)) }
                    }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .frame(height: 100)
                .background(playerBackground)
                .padding(.horizontal, 16)
            }
        }
    }

    private var playerBackground: some View {
        RoundedRectangle(cornerRadius: 17, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.14, blue: 0.14),
                                          Color(red: 0.09, green: 0.095, blue: 0.105)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.07)) }
    }

    func mediaEmptyRow() -> some View {
        HStack(spacing: 13) {
            Image(systemName: "music.note")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.white.opacity(0.70))
                .frame(width: 56, height: 56)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 4) {
                Text("Nothing playing").font(.system(size: 16, weight: .semibold))
                Text("Play audio in Music or Spotify.").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            if let music = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
                Button("Open Music") { NSWorkspace.shared.open(music) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 100)
        .background(playerBackground)
        .padding(.horizontal, 16)
    }

    func slidersRow() -> some View {
        VStack(spacing: 8) {
            SliderLine(symbol: model.muted || model.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                       value: model.muted ? 0 : model.volume, tint: .white,
                       tapSymbol: { model.actions.toggleMute() }) { model.actions.setVolume($0) }
            if let level = model.brightness {
                SliderLine(symbol: "sun.max.fill", value: level, tint: sunYellow, tapSymbol: nil) { model.actions.setBrightness($0) }
            }
        }
        .padding(.horizontal, 16)
    }

    func togglesRow() -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        return LazyVGrid(columns: columns, spacing: 8) {
            ToggleTile(symbol: model.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", title: model.muted ? "Muted" : "Sound",
                       on: !model.muted, tint: .white) { model.actions.toggleMute() }
            ToggleTile(symbol: "cup.and.saucer.fill", title: "Keep awake", on: model.keepAwake, tint: amber) { model.actions.toggleKeepAwake() }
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
    var level: Float
    var tint: Color

    var body: some View {
        let clamped = CGFloat(min(max(level, 0), 1))
        HStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule().fill(tint).frame(width: max(4, geo.size.width * clamped))
                }
            }
            .frame(width: 72, height: 6)
            Text("\(Int((clamped * 100).rounded()))")
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 24, alignment: .trailing)
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.9), value: level)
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
    var image: NSImage?
    var sample = false
    var size: CGFloat
    var radius: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else if sample {
                DuskSleeve()
            } else {
                ZStack {
                    LinearGradient(colors: [purple.opacity(0.9), mint.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.45, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Four bars that dance while music plays and settle flat when paused.
struct Equalizer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var playing: Bool
    var tint: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !playing || reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<4, id: \.self) { i in
                    let phase = sin(t * (5.5 + Double(i) * 1.7) + Double(i) * 1.3)
                    Capsule().fill(tint).frame(width: 3, height: playing && !reduceMotion ? 5 + 9 * CGFloat((phase + 1) / 2) : 3)
                }
            }
            .frame(height: 16)
        }
    }
}

struct Scrubber: View {
    let np: NowPlaying
    let now: Date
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
                    guard np.duration > 0, geo.size.width > 0 else { return }
                    seek(np.duration * min(max(value.location.x / geo.size.width, 0), 1))
                })
            }
            .frame(height: 18)
            .accessibilityElement()
            .accessibilityLabel("Playback position")
            .accessibilityValue(Self.time(elapsed))
            .accessibilityAdjustableAction { direction in
                guard np.duration > 0 else { return }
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
    let value: Float
    let tint: Color
    let tapSymbol: (() -> Void)?
    let set: (Float) -> Void

    var body: some View {
        let clamped = CGFloat(min(max(value, 0), 1))
        HStack(spacing: 10) {
            Button { tapSymbol?() } label: {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 20)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Toggle mute")
            .disabled(tapSymbol == nil)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule().fill(tint).frame(width: max(8, geo.size.width * clamped))
                }
                .frame(height: 8)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    guard geo.size.width > 0 else { return }
                    set(Float(min(max(g.location.x / geo.size.width, 0), 1)))
                })
            }
            .frame(height: 24)
            .accessibilityElement()
            .accessibilityLabel(tapSymbol == nil ? "Brightness" : "Volume")
            .accessibilityValue("\\(Int((clamped * 100).rounded())) percent")
            .accessibilityAdjustableAction { direction in
                set(min(1, max(0, value + (direction == .increment ? 0.05 : -0.05))))
            }
            Text("\(Int((clamped * 100).rounded()))")
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 26, alignment: .trailing)
        }
        .frame(height: 24)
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
