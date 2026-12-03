import AppKit
import AudioToolbox
import CoreAudio
import CoreWLAN
import IOKit.ps
import IOKit.pwr_mgt

// The notch's "system" side, in the spirit of Sapphire / NotchNook / Boring Notch:
// now playing with controls, a volume + brightness HUD, battery and charging alerts, and quick toggles.
// Spotify provides a remote artwork URL; other readings come from local macOS services.

// MARK: - Now playing

/// What's playing: Spotify or Music (AppleScript), or any app where macOS still allows MediaRemote.
struct NowPlaying: Equatable, Sendable {
    enum Source: String, Hashable, Sendable { case spotify = "Spotify", music = "Music", system = "Now Playing" }
    struct TrackKey: Hashable, Sendable {
        enum Identity: Hashable, Sendable {
            case playerID(String)
            case metadata(title: String, artist: String, album: String)
        }

        let source: Source
        let identity: Identity
    }
    var source: Source
    var title: String
    var artist: String
    var album: String
    var playing: Bool
    /// Seconds into the track when it was read (`sampled`).
    var position: Double
    var duration: Double
    var sampled: Date
    var trackID: String
    var artworkURL: String?

    var key: TrackKey {
        let identity: TrackKey.Identity = source == .system || trackID.isEmpty
            ? .metadata(title: title, artist: artist, album: album)
            : .playerID(trackID)
        return TrackKey(source: source, identity: identity)
    }

    func elapsed(at now: Date) -> Double {
        let p = playing ? position + now.timeIntervalSince(sampled) : position
        return duration > 0 ? min(max(p, 0), duration) : max(p, 0)
    }
}

enum MediaCommand: Sendable { case toggle, next, previous, seek(Double) }

/// Runs AppleScript off the main thread, one script at a time.
final class ScriptRunner: @unchecked Sendable {
    static let shared = ScriptRunner()
    private let queue = DispatchQueue(label: "com.waitasecond.island.scripts")

    func run(_ source: String, done: (@Sendable (String?) -> Void)? = nil) {
        queue.async {
            var error: NSDictionary?
            let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
            let text = error == nil ? result?.stringValue : nil
            if let done { DispatchQueue.main.async { done(text) } }
        }
    }

    func data(_ source: String, done: @escaping @Sendable (Data?) -> Void) {
        queue.async {
            var error: NSDictionary?
            let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
            let data = error == nil ? result?.data : nil
            DispatchQueue.main.async { done(data) }
        }
    }
}

/// Player notifications deliver track changes immediately. A slower reconciliation pass picks up
/// seeks, missed notifications and players that only expose the system now-playing interface.
@MainActor
final class NowPlayingMonitor {
    var onChange: (NowPlaying?) -> Void = { _ in }
    var onArtwork: (NSImage?) -> Void = { _ in }
    private(set) var current: NowPlaying?
    private var timer: Timer?
    private var artworkID: String?
    private var polling = false
    private var needsRefresh = false
    private var distributedObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []

    private static let spotifyID = "com.spotify.client"
    private static let musicID = "com.apple.Music"
    private static let separator = "|~|"

    func start() {
        for name in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            let token = DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name(name), object: nil, queue: .main
            ) { [weak self] _ in MainActor.assumeIsolated { self?.poll() } }
            distributedObservers.append(token)
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated {
                    if app?.bundleIdentifier == Self.spotifyID || app?.bundleIdentifier == Self.musicID { self?.poll() }
                }
            })
        }
        poll()
    }

    private func schedulePoll() {
        timer?.invalidate()
        let interval: TimeInterval = current?.playing == true ? 5 : 12
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer?.tolerance = interval / 5
    }

    private static func script(for source: NowPlaying.Source) -> String {
        let duration = source == .spotify ? "((duration of t) / 1000)" : "(duration of t)"
        let art = source == .spotify ? "(artwork url of t)" : "\"\""
        let id = source == .spotify ? "(id of t)" : "(persistent ID of t)"
        return """
        tell application "\(source.rawValue)"
            if player state is stopped then return "stopped"
            set t to current track
            set sep to "\(separator)"
            return (player state as string) & sep & (name of t) & sep & (artist of t) & sep & (album of t) & sep & (player position as string) & sep & (\(duration) as string) & sep & \(art) & sep & \(id)
        end tell
        """
    }

    private static func parse(_ text: String, source: NowPlaying.Source) -> NowPlaying? {
        let parts = text.components(separatedBy: separator)
        guard parts.count >= 8 else { return nil }
        func number(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        return NowPlaying(source: source, title: parts[1], artist: parts[2], album: parts[3],
                          playing: parts[0] == "playing", position: number(parts[4]), duration: number(parts[5]),
                          sampled: Date(), trackID: parts[7], artworkURL: parts[6].isEmpty ? nil : parts[6])
    }

    private func poll() {
        if polling { needsRefresh = true; return }
        timer?.invalidate()
        polling = true
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        var sources: [NowPlaying.Source] = []
        if running.contains(Self.spotifyID) { sources.append(.spotify) }
        if running.contains(Self.musicID) { sources.append(.music) }
        guard !sources.isEmpty else { pollSystem(); return }
        read(sources, found: [])
    }

    /// Reads each running player in turn and keeps the one that's playing (else the first with a track).
    private func read(_ sources: [NowPlaying.Source], found: [NowPlaying]) {
        guard let source = sources.first else {
            if let pick = found.first(where: { $0.playing }) ?? found.first {
                publish(pick)
                finishPoll()
            } else { pollSystem() }
            return
        }
        ScriptRunner.shared.run(Self.script(for: source)) { [weak self] text in
            MainActor.assumeIsolated {
                guard let self else { return }
                var found = found
                if let text, let np = Self.parse(text, source: source) { found.append(np) }
                self.read(Array(sources.dropFirst()), found: found)
            }
        }
    }

    private func pollSystem() {
        MediaRemote.nowPlaying { [weak self] np, art in
            guard let self else { return }
            if np?.trackID != self.artworkID {
                self.artworkID = np?.trackID
                self.onArtwork(art.flatMap(NSImage.init(data:)))
            }
            self.updateCurrent(np)
            self.finishPoll()
        }
    }

    private func finishPoll() {
        polling = false
        if needsRefresh {
            needsRefresh = false
            poll()
        } else { schedulePoll() }
    }

    private func updateCurrent(_ next: NowPlaying?) {
        guard current != next else { return }
        current = next
        onChange(next)
    }

    private func publish(_ np: NowPlaying) {
        updateCurrent(np)
        guard np.trackID != artworkID else { return }
        artworkID = np.trackID
        let id = np.trackID
        onArtwork(nil)
        if let url = np.artworkURL.flatMap(URL.init(string:)) {
            Task { [weak self] in
                let data = try? await URLSession.shared.data(from: url).0
                guard let self, self.artworkID == id else { return }
                self.onArtwork(data.flatMap(NSImage.init(data:)))
            }
        } else if np.source == .music {
            ScriptRunner.shared.data("tell application \"Music\" to get raw data of artwork 1 of current track") { [weak self] data in
                MainActor.assumeIsolated {
                    guard let self, self.artworkID == id else { return }
                    self.onArtwork(data.flatMap(NSImage.init(data:)))
                }
            }
        }
    }

    func send(_ command: MediaCommand) {
        guard let np = current, np.source != .system else {
            MediaRemote.send(command)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in MainActor.assumeIsolated { self?.poll() } }
            return
        }
        let verb: String
        var optimistic = np
        optimistic.position = np.elapsed(at: Date())
        optimistic.sampled = Date()
        switch command {
        case .toggle: verb = "playpause"; optimistic.playing.toggle()
        case .next: verb = "next track"
        case .previous: verb = "previous track"
        case .seek(let seconds): verb = "set player position to \(Int(seconds))"; optimistic.position = seconds
        }
        // Answer the click at once; the next read confirms it.
        current = optimistic
        onChange(optimistic)
        ScriptRunner.shared.run("tell application \"\(np.source.rawValue)\" to \(verb)") { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }
}

/// The private MediaRemote framework: system-wide play/pause/skip for any player (browser, Podcasts…).
/// Reading what's playing returns nothing on macOS 15.4+ for apps Apple hasn't entitled; Spotify and Music
/// still work through AppleScript.
enum MediaRemote {
    nonisolated(unsafe) private static let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY)
    private typealias SendCommand = @convention(c) (UInt32, CFDictionary?) -> Bool
    private typealias GetInfo = @convention(c) (DispatchQueue, @escaping @convention(block) (CFDictionary?) -> Void) -> Void

    static func send(_ command: MediaCommand) {
        guard let h = handle, let symbol = dlsym(h, "MRMediaRemoteSendCommand") else { return }
        let code: UInt32
        switch command {
        case .toggle: code = 2
        case .next: code = 4
        case .previous: code = 5
        case .seek: return
        }
        _ = unsafeBitCast(symbol, to: SendCommand.self)(code, nil)
    }

    @MainActor static func nowPlaying(_ done: @escaping @MainActor (NowPlaying?, Data?) -> Void) {
        guard let h = handle, let symbol = dlsym(h, "MRMediaRemoteGetNowPlayingInfo") else { done(nil, nil); return }
        unsafeBitCast(symbol, to: GetInfo.self)(DispatchQueue.main) { dict in
            let info = (dict.map { $0 as NSDictionary } as? [String: Any]) ?? [:]
            let title = info["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? ""
            var result: NowPlaying?
            if !title.isEmpty {
                let artist = info["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? ""
                let rate = info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double ?? 0
                let elapsed = info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? Double ?? 0
                let stamp = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date ?? Date()
                result = NowPlaying(source: .system, title: title, artist: artist,
                                    album: info["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? "",
                                    playing: rate > 0, position: elapsed, duration: info["kMRMediaRemoteNowPlayingInfoDuration"] as? Double ?? 0,
                                    sampled: stamp, trackID: title + "|" + artist, artworkURL: nil)
            }
            let art = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data
            MainActor.assumeIsolated { done(result, art) }
        }
    }
}

// MARK: - Volume (CoreAudio, public API)

@MainActor
final class AudioController {
    /// (volume 0…1, muted)
    var onChange: (Float, Bool) -> Void = { _, _ in }
    private(set) var volume: Float = 0
    private(set) var muted = false
    private var device = AudioDeviceID(0)
    private var volumeListeners: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []

    func start() {
        device = Self.defaultDevice()
        (volume, muted) = read()
        listen(to: device)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.main) { [weak self] _, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let next = Self.defaultDevice()
                guard self.device != next else { return }
                for (address, block) in self.volumeListeners {
                    var address = address
                    AudioObjectRemovePropertyListenerBlock(self.device, &address, .main, block)
                }
                self.volumeListeners.removeAll()
                self.device = next
                self.listen(to: self.device)
                self.changed()
            }
        }
    }

    private static func defaultDevice() -> AudioDeviceID {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return id
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    private func read() -> (Float, Bool) {
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        var volumeAddress = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        AudioObjectGetPropertyData(device, &volumeAddress, 0, nil, &size, &value)
        var mute = UInt32(0)
        size = UInt32(MemoryLayout<UInt32>.size)
        var muteAddress = Self.address(kAudioDevicePropertyMute)
        AudioObjectGetPropertyData(device, &muteAddress, 0, nil, &size, &mute)
        return (value, mute != 0)
    }

    private func listen(to device: AudioDeviceID) {
        guard device != kAudioObjectUnknown else { return }
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var address = Self.address(selector)
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated { self?.changed() }
            }
            if AudioObjectAddPropertyListenerBlock(device, &address, .main, block) == noErr {
                volumeListeners.append((address, block))
            }
        }
    }

    private func changed() {
        let (v, m) = read()
        guard abs(v - volume) > 0.001 || m != muted else { return }
        volume = v
        muted = m
        onChange(v, m)
    }

    @discardableResult func setVolume(_ level: Float) -> Bool {
        var value = Float32(min(max(level, 0), 1))
        var address = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr else { return false }
        if muted, value > 0 { _ = setMuted(false) }
        changed()
        return true
    }

    @discardableResult func toggleMute() -> Bool { setMuted(!muted) }

    private func setMuted(_ on: Bool) -> Bool {
        var value = UInt32(on ? 1 : 0)
        var address = Self.address(kAudioDevicePropertyMute)
        guard AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr else { return false }
        changed()
        return true
    }
}

// MARK: - Brightness (private DisplayServices; built-in display)

@MainActor
final class BrightnessController {
    nonisolated(unsafe) private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private typealias GetFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (UInt32, Float) -> Int32

    var onChange: (Float) -> Void = { _ in }
    private(set) var level: Float?
    private var timer: Timer?
    private let display = BrightnessController.builtinDisplay()
    /// Our own slider moves it too: don't flash the HUD for those.
    private var quietUntil = Date.distantPast

    private static func builtinDisplay() -> CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(8, &ids, &count)
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }

    func read() -> Float? {
        guard let h = Self.handle, let symbol = dlsym(h, "DisplayServicesGetBrightness") else { return nil }
        var value: Float = 0
        return unsafeBitCast(symbol, to: GetFn.self)(display, &value) == 0 ? value : nil
    }

    @discardableResult func set(_ value: Float) -> Bool {
        guard let h = Self.handle, let symbol = dlsym(h, "DisplayServicesSetBrightness") else { return false }
        let v = min(max(value, 0), 1)
        guard unsafeBitCast(symbol, to: SetFn.self)(display, v) == 0 else { return false }
        level = v
        quietUntil = Date().addingTimeInterval(0.6)
        return true
    }

    /// Hardware keys handled by the island update immediately. Reconcile Control Centre and
    /// non-intercepted changes periodically, allowing macOS to coalesce wakeups.
    func start() {
        level = read()
        guard level != nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let value = self.read() else { return }
                if let old = self.level, abs(value - old) > 0.004 {
                    self.level = value
                    if Date() > self.quietUntil { self.onChange(value) }
                }
            }
        }
        timer?.tolerance = 0.2
    }
}

// MARK: - Battery (IOKit power sources, public API)

struct BatteryState: Equatable, Sendable {
    var percent: Int
    var charging: Bool
    var pluggedIn: Bool
    /// Time to empty on battery, or to full while charging.
    var minutesLeft: Int?
}

extension Notification.Name {
    static let islandPowerChanged = Notification.Name("com.waitasecond.island.powerChanged")
}

@MainActor
final class BatteryMonitor {
    /// (new, previous)
    var onChange: (BatteryState, BatteryState?) -> Void = { _, _ in }
    private(set) var state: BatteryState?
    private var source: CFRunLoopSource?
    private var timer: Timer?
    private var observer: NSObjectProtocol?

    func start() {
        let callback: IOPowerSourceCallbackType = { _ in
            NotificationCenter.default.post(name: .islandPowerChanged, object: nil)
        }
        if let s = IOPSNotificationCreateRunLoopSource(callback, nil)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), s, .defaultMode)
            source = s
        }
        observer = NotificationCenter.default.addObserver(forName: .islandPowerChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        if source == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            timer?.tolerance = 10
        }
        refresh()
    }

    func refresh() {
        guard let next = Self.current(), next != state else { return }
        let previous = state
        state = next
        onChange(next, previous)
    }

    static func current() -> BatteryState? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let current = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let plugged = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let minutes = (plugged ? d[kIOPSTimeToFullChargeKey] : d[kIOPSTimeToEmptyKey]) as? Int
            return BatteryState(percent: Int((Double(current) / Double(Swift.max(max, 1)) * 100).rounded()),
                                charging: d[kIOPSIsChargingKey] as? Bool ?? false, pluggedIn: plugged,
                                minutesLeft: minutes.flatMap { $0 > 0 ? $0 : nil })
        }
        return nil
    }
}

// MARK: - Quick toggles

@MainActor
final class SystemToggles {
    private var assertion: IOPMAssertionID = 0
    private(set) var keepAwake = false

    /// Keeps the display awake (like `caffeinate -d`) until switched off or the app quits.
    @discardableResult func toggleKeepAwake() -> Bool {
        if keepAwake {
            IOPMAssertionRelease(assertion)
            keepAwake = false
        } else {
            keepAwake = IOPMAssertionCreateWithName("PreventUserIdleDisplaySleep" as CFString,
                                                    IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                    "Wait a Second: keep awake" as CFString, &assertion) == kIOReturnSuccess
        }
        return keepAwake
    }

    var wifiOn: Bool { CWWiFiClient.shared().interface()?.powerOn() ?? false }

    @discardableResult func toggleWiFi() -> Bool {
        guard let wifi = CWWiFiClient.shared().interface() else { return false }
        try? wifi.setPower(!wifi.powerOn())
        return wifi.powerOn()
    }

    var darkMode: Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }

    /// Asks System Events (macOS shows an Automation prompt the first time).
    func toggleDarkMode(completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        ScriptRunner.shared.run("""
        tell application "System Events" to tell appearance preferences
            set dark mode to not dark mode
            return dark mode as string
        end tell
        """) { result in
            guard let result, ["true", "false"].contains(result) else { return }
            MainActor.assumeIsolated { completion(result == "true") }
        }
    }

    func lockScreen() {
        typealias Lock = @convention(c) () -> Int32
        if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
           let symbol = dlsym(h, "SACLockScreenImmediate") {
            _ = unsafeBitCast(symbol, to: Lock.self)()
        } else {
            sleepDisplay()
        }
    }

    func sleepDisplay() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["displaysleepnow"]
        try? p.run()
    }

    func screenshot() {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"),
                                           configuration: NSWorkspace.OpenConfiguration())
    }
}

// MARK: - Wiring

/// What the island's system controls call; filled in by `SystemServices`.
struct SystemActions {
    var media: (MediaCommand) -> Void = { _ in }
    var setVolume: (Float) -> Void = { _ in }
    var toggleMute: () -> Void = {}
    var setBrightness: (Float) -> Void = { _ in }
    var toggleKeepAwake: () -> Void = {}
    var toggleWiFi: () -> Void = {}
    var toggleDarkMode: () -> Void = {}
    var lock: () -> Void = {}
    var sleepDisplay: () -> Void = {}
    var screenshot: () -> Void = {}
}

/// Owns the monitors and feeds the island model.
@MainActor
final class SystemServices {
    let nowPlaying = NowPlayingMonitor()
    let audio = AudioController()
    let brightness = BrightnessController()
    let battery = BatteryMonitor()
    let toggles = SystemToggles()
    let keys = MediaKeyInterceptor()

    func start(model: IslandModel) {
        let step: Float = 1.0 / 16   // the same steps as the macOS keys
        keys.onKey = { [weak self, weak model] key in
            guard let self, let model else { return false }
            switch key {
            case .volumeUp, .volumeDown:
                let next = min(max(((self.audio.volume / step).rounded() + (key == .volumeUp ? 1 : -1)) * step, 0), 1)
                guard self.audio.setVolume(next) else { return false }
                model.flash(.volume(self.audio.volume, muted: self.audio.muted))
            case .mute:
                guard self.audio.toggleMute() else { return false }
                model.flash(.volume(self.audio.volume, muted: self.audio.muted))
            case .brightnessUp, .brightnessDown:
                guard let current = self.brightness.level else { return false }
                let next = min(max(((current / step).rounded() + (key == .brightnessUp ? 1 : -1)) * step, 0), 1)
                guard self.brightness.set(next) else { return false }
                model.brightness = next
                model.flash(.brightness(next))
            }
            return true
        }
        nowPlaying.onChange = { [weak model] np in model?.nowPlaying = np }
        nowPlaying.onArtwork = { [weak model] image in model?.artwork = image }
        audio.onChange = { [weak model] volume, muted in
            model?.volume = volume
            model?.muted = muted

        }
        brightness.onChange = { [weak model] level in
            model?.brightness = level

        }
        battery.onChange = { [weak model] state, previous in
            model?.battery = state
            guard let model, let previous else { return }
            if state.pluggedIn, !previous.pluggedIn {
                model.flash(.charging(state.percent), seconds: 3)
            } else if !state.pluggedIn, previous.pluggedIn {
                model.flash(.onBattery(state.percent), seconds: 2.4)
            } else if !state.pluggedIn, [20, 10, 5].contains(where: { state.percent <= $0 && previous.percent > $0 }) {
                model.flash(.lowBattery(state.percent), seconds: 4)
            } else if state.pluggedIn, state.percent == 100, previous.percent < 100 {
                model.flash(.charged, seconds: 3)
            }
        }

        model.actions = SystemActions(
            media: { [weak self] command in self?.nowPlaying.send(command) },
            setVolume: { [weak self] level in _ = self?.audio.setVolume(level) },
            toggleMute: { [weak self] in self?.audio.toggleMute() },
            setBrightness: { [weak self, weak model] level in
                guard let self, self.brightness.set(level) else { return }
                model?.brightness = self.brightness.level
            },
            toggleKeepAwake: { [weak self, weak model] in
                guard let self else { return }
                model?.keepAwake = self.toggles.toggleKeepAwake()
            },
            toggleWiFi: { [weak self, weak model] in
                guard let self else { return }
                model?.wifiOn = self.toggles.toggleWiFi()
            },
            toggleDarkMode: { [weak self, weak model] in
                self?.toggles.toggleDarkMode { [weak model] darkMode in model?.darkMode = darkMode }
            },
            lock: { [weak self] in self?.toggles.lockScreen() },
            sleepDisplay: { [weak self] in self?.toggles.sleepDisplay() },
            screenshot: { [weak self] in self?.toggles.screenshot() })

        nowPlaying.start()
        audio.start()
        keys.start()
        brightness.start()
        battery.start()
        model.volume = audio.volume
        model.muted = audio.muted
        model.brightness = brightness.level
        model.battery = battery.state
        model.wifiOn = toggles.wifiOn
        model.darkMode = toggles.darkMode
    }
}

// MARK: - Optional media key interception

/// Applies supported plain media keys at the user-session tap after Accessibility authorization.
@MainActor
final class MediaKeyInterceptor {
    enum Key: Hashable { case volumeUp, volumeDown, mute, brightnessUp, brightnessDown }
    enum Phase { case down(isRepeat: Bool, unmodified: Bool), up }
    var onKey: (Key) -> Bool = { _ in false }
    private var handledKeys: Set<Key> = []
    fileprivate static var current: MediaKeyInterceptor?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var authorizationRetry: Task<Void, Never>?

    func start() {
        Self.current = self
        _ = install()
    }

    func stop() {
        authorizationRetry?.cancel()
        authorizationRetry = nil
        handledKeys.removeAll()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        if Self.current === self { Self.current = nil }
    }

    var isInstalled: Bool { tap.map { CFMachPortIsValid($0) && CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func requestAccess() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        guard !install(), authorizationRetry == nil else { return }
        // Check briefly while the user is responding to the permission prompt.
        authorizationRetry = Task { [weak self] in
            for _ in 0..<15 {
                do { try await Task.sleep(for: .seconds(2)) }
                catch { return }
                guard let self, !Task.isCancelled else { return }
                if self.install() { break }
            }
            self?.authorizationRetry = nil
        }
    }

    func consume(_ key: Key, phase: Phase) -> Bool {
        switch phase {
        case .up:
            return handledKeys.remove(key) != nil
        case .down(let isRepeat, let unmodified):
            // Once a down or repeat reaches macOS, its release must reach macOS too.
            guard unmodified, !isRepeat || handledKeys.contains(key), onKey(key) else {
                handledKeys.remove(key)
                return false
            }
            handledKeys.insert(key)
            return true
        }
    }

    fileprivate func tapDisabled(recover: Bool) {
        handledKeys.removeAll()
        if recover, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }

    private func install() -> Bool {
        // Preflight silently so launching the island never opens a media-key consent prompt.
        guard AXIsProcessTrusted() else { return false }
        if let tap, CFMachPortIsValid(tap) {
            CGEvent.tapEnable(tap: tap, enable: true)
            return isInstalled
        }
        let mask = CGEventMask(1 << 14) | CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: mediaKeyCallback, userInfo: nil),
              let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return false }
        if let old = self.source { CFRunLoopRemoveSource(CFRunLoopGetMain(), old, .commonModes) }
        self.tap = tap
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return isInstalled
    }
}

/// Runs on the main run loop. NX_SYSDEFINED (14) subtype 8 carries the media keys; some keyboards send
/// brightness as key codes 144/145 instead.
private func mediaKeyCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        MainActor.assumeIsolated {
            MediaKeyInterceptor.current?.tapDisabled(recover: type == .tapDisabledByTimeout)
        }
        return Unmanaged.passUnretained(event)
    }
    var key: MediaKeyInterceptor.Key?
    var down = false
    var isRepeat = false
    if type.rawValue == 14, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8 {
        let state = (ns.data1 & 0xFF00) >> 8
        guard state == 0xA || state == 0xB else { return Unmanaged.passUnretained(event) }
        down = state == 0xA
        isRepeat = ns.data1 & 1 != 0
        switch (ns.data1 & 0xFFFF0000) >> 16 {
        case 0: key = .volumeUp
        case 1: key = .volumeDown
        case 7: key = .mute
        case 2: key = .brightnessUp
        case 3: key = .brightnessDown
        default: break
        }
    } else if type == .keyDown || type == .keyUp {
        switch event.getIntegerValueField(.keyboardEventKeycode) {
        case 144: key = .brightnessUp
        case 145: key = .brightnessDown
        default: break
        }
        down = type == .keyDown
        isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
    }
    guard let key else { return Unmanaged.passUnretained(event) }
    let plainKey = event.flags.intersection([.maskShift, .maskControl, .maskAlternate, .maskCommand]).isEmpty
    let consumed = MainActor.assumeIsolated {
        MediaKeyInterceptor.current?.consume(key, phase: down ? .down(isRepeat: isRepeat, unmodified: plainKey) : .up) == true
    }
    return consumed ? nil : Unmanaged.passUnretained(event)
}
