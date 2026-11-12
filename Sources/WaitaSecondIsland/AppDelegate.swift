import AppKit
import IslandCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = IslandModel()
    private var island: IslandPanelController?
    private var statusItem: NSStatusItem?
    private var bridge: BridgeServer?
    private let recorder = UsageRecorder()
    private lazy var stats = StatsModel(recorder: recorder) { [weak self] command in self?.bridge?.send(command) }
    private lazy var statsWindow = StatsWindowController(model: stats)

    func applicationDidFinishLaunching(_ notification: Notification) {
        recorder.start()
        startBridge()
        model.openStats = { [weak self] in self?.statsWindow.show() }
        island = IslandPanelController(model: model)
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
                Task { @MainActor in model.connected = connected; self?.stats.connected = connected }
            })
        do {
            try server.start()
        } catch {
            NSLog("[island] could not open the bridge socket: \(error)")
        }
        model.send = { [weak server] command in server?.send(command) }
        bridge = server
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
