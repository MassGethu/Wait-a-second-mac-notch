import AppKit
import CryptoKit
import IslandCore

@MainActor @Observable
final class ChromeWorkspaces {
    enum Connection { case disconnected, connecting, permission, ready }

    private enum Operation {
        case capture(name: String, close: Bool)
        case close(saved: Int, skipped: Int)
        case waitingForChrome(ChromeWorkspace)
        case restore(workspaceID: UUID)
    }

    private struct Request: Encodable {
        let v = Bridge.protocolVersion
        let type = "WORKSPACE"
        let action: String
        var id: UUID?
        var scope: String?
        var close: Bool?
        var auto: Bool?
        var windows: [ChromeWorkspace.Window]?
    }

    let store: WorkspaceStore
    private(set) var connection: Connection = .disconnected
    private(set) var status: String?
    private(set) var busy = false
    private(set) var autoSnapshots: Bool
    private(set) var dueReminder: ChromeWorkspace?
    @ObservationIgnored var send: (Data) -> Void = { _ in }
    @ObservationIgnored var openExtension: () -> Void = {}
    @ObservationIgnored var requestKeyboard: () -> Void = {}
    @ObservationIgnored private var pending: (id: UUID, operation: Operation)?
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var defaults: UserDefaults?
    @ObservationIgnored private var reminderTimer: Timer?
    @ObservationIgnored private var shownReminders: [UUID: Date] = [:]
    @ObservationIgnored private var canPresentReminder: () -> Bool = { false }
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?
    private static let autoKey = "island.chromeWorkspaces.auto"

    init(store: WorkspaceStore = WorkspaceStore(), defaults: UserDefaults? = .standard) {
        self.store = store
        self.defaults = defaults
        autoSnapshots = defaults?.bool(forKey: Self.autoKey) ?? false
    }

    func start(canPresentReminder: @escaping () -> Bool) {
        self.canPresentReminder = canPresentReminder
        store.changed = { [weak self] in self?.refreshReminder() }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.refreshReminder() } }
        refreshReminder()
    }

    func stop() {
        reminderTimer?.invalidate()
        reminderTimer = nil
        dueReminder = nil
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        finish()
    }

    func setReminder(_ workspace: ChromeWorkspace, date: Date?) {
        guard var current = store.items.first(where: { $0.id == workspace.id }) else { return }
        current.reminder = date
        current.updatedAt = .now
        store.edit(current)
    }

    static func taskScope(_ accountScope: String) -> String {
        SHA256.hash(data: Data(accountScope.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func linkedWorkspace(taskID: String, accountScope: String) -> ChromeWorkspace? {
        let scope = Self.taskScope(accountScope)
        return store.items.filter { $0.studyTaskID == taskID && $0.studyScope == scope }
            .max { $0.updatedAt < $1.updatedAt }
    }

    private func refreshReminder() {
        let now = Date()
        if let visible = dueReminder, let item = store.items.first(where: { $0.id == visible.id }),
           item.reminder == visible.reminder {
            dueReminder = item
            return
        }
        dueReminder = nil
        reminderTimer?.invalidate()
        reminderTimer = nil
        shownReminders = shownReminders.filter { id, date in
            store.items.contains { $0.id == id && $0.reminder == date }
        }
        let next = store.items.compactMap { item in item.reminder.map { ($0, item) } }
            .filter { shownReminders[$0.1.id] != $0.0 }
            .min { $0.0 < $1.0 }
        guard let (date, workspace) = next else { return }
        let nextCheck: Date
        if date > now {
            nextCheck = date
        } else if canPresentReminder() {
            shownReminders[workspace.id] = date
            dueReminder = workspace
            nextCheck = now.addingTimeInterval(20)
        } else {
            nextCheck = now.addingTimeInterval(30)
        }
        let timer = Timer(fire: nextCheck, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.dueReminder = nil
                self?.refreshReminder()
            }
        }
        timer.tolerance = 2
        reminderTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func connected(_ connected: Bool) {
        connection = connected ? .connecting : .disconnected
        if connected {
            send(Request(action: "configure", auto: autoSnapshots))
        } else if let pending {
            switch pending.operation {
            case .close: status = "Workspace saved. Check Chrome to see which tabs closed."
            case .capture: status = "Chrome disconnected before the workspace was saved."
            case .restore: status = "Chrome disconnected. Check for restored tabs before trying again."
            case .waitingForChrome: return
            }
            finish()
        }
    }

    func enableAutoSnapshots(_ enabled: Bool) {
        autoSnapshots = enabled
        defaults?.set(enabled, forKey: Self.autoKey)
        send(Request(action: "configure", auto: enabled))
    }

    func capture(name: String, scope: WorkspaceCaptureScope, close: Bool) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard connection == .ready, !busy, !title.isEmpty, title.utf8.count <= 256 else { return }
        let id = UUID()
        begin(id, .capture(name: title, close: close))
        send(Request(action: "capture", id: id, scope: scope.rawValue, close: close))
    }

    func restore(_ workspace: ChromeWorkspace) {
        guard !busy, connection != .permission, workspace.isValid else { return }
        let id = UUID()
        guard connection != .ready else { restore(workspace, id: id); return }
        guard let chrome = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") else {
            status = "Google Chrome is unavailable."
            return
        }
        begin(id, .waitingForChrome(workspace))
        NSWorkspace.shared.openApplication(at: chrome, configuration: NSWorkspace.OpenConfiguration()) { [weak self] app, _ in
            guard app == nil else { return }
            Task { @MainActor in
                guard let self, self.pending?.id == id else { return }
                self.status = "Google Chrome could not open."
                self.finish()
            }
        }
    }

    private func restore(_ workspace: ChromeWorkspace, id: UUID) {
        begin(id, .restore(workspaceID: workspace.id))
        send(Request(action: "restore", id: id, windows: workspace.windows))
    }

    func receive(_ message: ChromeWorkspaceMessage) {
        guard connection != .disconnected else { return }
        switch message.action {
        case .ready:
            connection = .ready
            if let pending, case .waitingForChrome(let workspace) = pending.operation {
                restore(workspace, id: pending.id)
            }
        case .permission:
            connection = .permission
            if pending != nil {
                status = "Chrome tab access is unavailable."
                finish()
            }
        case .recovery:
            guard autoSnapshots, let windows = message.windows else { return }
            store.capture(ChromeWorkspace(name: "Automatic snapshot", createdAt: .now, source: .recovery, windows: windows))
        default:
            guard let pending, message.id == pending.id else { return }
            receiveResult(message, for: pending.operation, id: pending.id)
        }
    }

    private func receiveResult(_ message: ChromeWorkspaceMessage, for operation: Operation, id: UUID) {
        switch (operation, message.action) {
        case (.capture(let name, let close), .capture):
            guard let windows = message.windows else { return }
            let workspace = ChromeWorkspace(id: id, name: name, createdAt: .now, source: .saved, windows: windows)
            guard store.capture(workspace) else {
                status = "Workspace could not be saved. Chrome tabs are still open."
                finish()
                return
            }
            let skipped = message.skipped ?? 0
            if close {
                begin(id, .close(saved: workspace.tabCount, skipped: skipped))
                send(Request(action: "commit", id: id))
                return
            }
            status = "Saved \(workspace.tabCount) tabs." + skippedSuffix(skipped)
        case (.close(let saved, let skipped), .closed):
            status = "Saved and closed \(saved) tabs." + skippedSuffix(skipped)
        case (.close, .changed):
            status = "Workspace saved. Tabs changed before closing, so they were left open."
        case (.close, .error):
            status = "Workspace saved. Check Chrome for any tabs that stayed open."
        case (.restore(let workspaceID), .restored):
            status = "Workspace restored."
            if let item = store.items.first(where: { $0.id == workspaceID }), let reminder = item.reminder, reminder <= .now {
                setReminder(item, date: nil)
            }
        case (.restore, .error):
            status = "Chrome could not restore the whole workspace. Check the new windows."
        case (.capture, .error):
            status = "No tabs were saved. Check the window, tab selection, or group."
        default:
            return
        }
        finish()
    }

    private func skippedSuffix(_ count: Int) -> String {
        count == 0 ? "" : " \(count) unsupported tabs stayed open."
    }

    private func begin(_ id: UUID, _ operation: Operation) {
        timeout?.cancel()
        pending = (id, operation)
        busy = true
        status = nil
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, let self, self.pending?.id == id else { return }
            switch operation {
            case .close: self.status = "Workspace saved. Check Chrome for closing status."
            case .capture: self.status = "Chrome did not reply. No tabs were closed."
            case .restore: self.status = "Chrome did not confirm restore. Check for new windows."
            case .waitingForChrome: self.status = "Chrome opened. Connect the Wait a Second extension, then try again."
            }
            self.finish()
        }
    }

    private func finish() {
        timeout?.cancel()
        timeout = nil
        pending = nil
        busy = false
    }

    private func send(_ request: Request) {
        guard let data = try? JSONEncoder().encode(request), data.count <= Frame.maxSize else { return }
        send(data)
    }
}
