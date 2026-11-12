import AppKit
import IslandCore

/// Records Mac screen time locally: which app is in front, and when the screen sleeps, locks or unlocks.
///
/// Only bundle identifiers, display names and times are stored, in `UsageLog` on this Mac. Window titles
/// and content are never read. None of these notifications need a permission prompt.
@MainActor
final class UsageRecorder {
    /// Not counted as use, but they end the previous app's time (Android's launcher / System UI rule).
    static let excluded: Set<String> = [Bundle.main.bundleIdentifier ?? "com.waitasecond.island",
                                        "com.apple.loginwindow", "com.apple.ScreenSaver.Engine"]
    static let heartbeatSeconds = 60.0

    let log: UsageLog
    private let aliveURL: URL
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var heartbeat: Timer?

    init(directory: URL = UsageLog.defaultDirectory()) {
        log = UsageLog(directory: directory)
        aliveURL = directory.appending(path: "alive")
    }

    func start() {
        let lastAlive = (try? String(contentsOf: aliveURL, encoding: .utf8)).flatMap { Int64($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        log.recover(lastAlive: lastAlive)
        resumeFrontmost()

        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.didActivateApplicationNotification) { [weak self] app in
            if let app { self?.resumed(app.id, app.name) }
        }
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observe(workspace, name) { [weak self] _ in self?.record(.screenOff) }
        }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { [weak self] _ in self?.record(.screenOn) }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] _ in
            self?.record(.unlock); self?.resumeFrontmost()
        }
        // Lock and unlock. These are posted by the system's login window; only their names are used.
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { [weak self] _ in self?.record(.screenOff) }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { [weak self] _ in
            self?.record(.unlock); self?.resumeFrontmost()
        }

        heartbeat = Timer.scheduledTimer(withTimeInterval: Self.heartbeatSeconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.beat() }
        }
        beat()
    }

    /// The app is quitting: stop counting whatever is in front.
    func stop() {
        record(.screenOff)
        log.save()
        heartbeat?.invalidate()
    }

    /// Screen time per day, with time during focus sessions counted from the extension's intervals.
    func days(focus: [ClosedRange<Int64>]) -> [String: MacDay] {
        log.days(nowMs: Date().epochMs, focus: focus, excluded: Self.excluded)
    }

    func compact(focus: [ClosedRange<Int64>]) {
        log.compact(nowMs: Date().epochMs, focus: focus, excluded: Self.excluded)
    }

    func name(_ bundleID: String) -> String { log.names[bundleID] ?? bundleID }

    // MARK: -

    /// The handler gets the activated app's bundle ID and name, if the notification carries one.
    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ handler: @escaping @MainActor ((id: String, name: String?)?) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { note in
            let running = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let app = running?.bundleIdentifier.map { (id: $0, name: running?.localizedName) }
            MainActor.assumeIsolated { handler(app) }
        }
        observers.append((center, token))
    }

    private func resumeFrontmost() {
        if let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier { resumed(id, app.localizedName) }
    }

    private func resumed(_ id: String, _ name: String?) {
        log.append(UsageEvent(time: Date().epochMs, app: id, type: .appResumed), name: name)
    }

    private func record(_ type: UsageEventType) {
        log.append(UsageEvent(time: Date().epochMs, type: type))
    }

    private func beat() {
        log.save()
        try? String(Date().epochMs).write(to: aliveURL, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: aliveURL.path)
    }
}
