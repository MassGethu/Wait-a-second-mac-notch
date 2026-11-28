import AppKit
import IslandCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = IslandModel()
    private var island: IslandPanelController?
    private var statusItem: NSStatusItem?
    private var bridge: BridgeServer?
    private let recorder = UsageRecorder()
    /// Now playing, volume/brightness HUD, battery and quick toggles.
    private let system = SystemServices()
    private lazy var stats = StatsModel(recorder: recorder) { [weak self] command in self?.bridge?.send(command) }
    private lazy var statsWindow = StatsWindowController(model: stats)

    func applicationDidFinishLaunching(_ notification: Notification) {
        recorder.start()
        startBridge()
        model.openStats = { [weak self] in self?.statsWindow.show() }
        island = IslandPanelController(model: model)
        system.start(model: model)
        // Debug: open the hover panel on a tab without the pointer, e.g. `--hover Controls`.
        if let i = CommandLine.arguments.firstIndex(of: "--hover"), i + 1 < CommandLine.arguments.count,
           let tab = IslandModel.Tab(rawValue: CommandLine.arguments[i + 1]) {
            model.tab = tab
            model.hovered = true
            model.pinnedHover = true
        }
        island?.show()
        installStatusItem()
        if CommandLine.arguments.contains("--demo") { model.startDemoScrolling() }
        if CommandLine.arguments.contains("--stats") { statsWindow.show() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        recorder.stop()
    }

    private func startBridge() {
        let model = model
        let server = BridgeServer(
            onMessage: { [weak self] message in
                switch message {
                case .snapshot(let snapshot):
                    // Log the state only, never the goal text.
                    NSLog("[island] snapshot: session=%@ mode=%@", snapshot.session == nil ? "none" : "active", snapshot.session?.mode.rawValue ?? "-")
                    Task { @MainActor in model.apply(snapshot) }
                case .aiRequest(let request):
                    Task { [weak self] in
                        let text = await MacLanguageModel.respond(system: request.system, user: request.user)
                        await MainActor.run { self?.bridge?.sendPayload(request.result(text)) }
                    }
                case .requestMacActivity:
                    Task { @MainActor in self?.sendMacActivity() }
                case .combinedStats(let summary):
                    Task { @MainActor in self?.stats.receiveCombined(summary) }
                case .stats(let stats):
                    NSLog("[island] stats: %ld days", stats.days.count)
                    Task { @MainActor in
                        self?.stats.receive(stats)
                        if let i = CommandLine.arguments.firstIndex(of: "--render-stats"), i + 1 < CommandLine.arguments.count {
                            self?.statsWindow.render(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
                        }
                    }
                }
            },
            onConnected: { [weak self] connected in
                Task { @MainActor in
                    model.connected = connected; self?.stats.connected = connected
                    // Offer Mac screen time straight away instead of waiting to be asked; the extension
                    // uploads it only when paired and ignores it otherwise.
                    if connected { self?.sendMacActivity() }
                }
            })
        do {
            try server.start()
        } catch {
            NSLog("[island] could not open the bridge socket: \(error)")
        }
        model.send = { [weak server, weak model] command in server?.sendPayload(command.json(sessionID: model?.session?.id)) }
        bridge = server
    }

    private func sendMacActivity() {
        let days = Days()
        let dates = days.range(ending: days.key(Date()), count: 30)
        let usage = recorder.days(focus: [])
        for (index, date) in dates.enumerated() {
            let rows: [[String: Any]] = usage[date].map { value in
                let apps = value.apps.sorted { $0.key < $1.key }.map { id, app -> [String: Any] in
                    ["name": recorder.name(id), "ms": app.foregroundMs, "opens": app.opens]
                }
                return [["source": "mac", "day": date, "focus": [], "attempts": 0, "redirects": 0,
                         "reels": 0, "shorts": 0, "usage": ["available": true, "totalMs": value.totalMs, "apps": apps]]]
            } ?? []
            let complete = index == dates.count - 1
            guard !rows.isEmpty || complete else { continue }
            let message: [String: Any] = ["v": Bridge.protocolVersion, "type": "MAC_ACTIVITY", "days": rows, "complete": complete]
            if let payload = try? JSONSerialization.data(withJSONObject: message) { bridge?.sendPayload(payload) }
        }
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "hourglass", accessibilityDescription: "Wait a Second")
        let menu = NSMenu()
        menu.addItem(withTitle: "Statistics & Insights…", action: #selector(showStats), keyEquivalent: "s").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Demo: +1 reel", action: #selector(demoPlusOne), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Demo: stop scrolling", action: #selector(demoStopScrolling), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Demo: messaging check-in", action: #selector(demoCheckin), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Demo: scheduled start", action: #selector(demoScheduled), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Wait a Second Island", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    @objc private func demoPlusOne() { model.demoNextVideo() }
    @objc private func demoStopScrolling() { model.stopDemoScrolling() }
    @objc private func demoCheckin() { model.demoCheckin() }
    @objc private func demoScheduled() { model.demoScheduled() }
    @objc private func showStats() { statsWindow.show() }
}
