import AppKit
import IslandCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = IslandModel()
    private var island: IslandPanelController?
    private var statusItem: NSStatusItem?
    private var bridge: BridgeServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        startBridge()
        island = IslandPanelController(model: model)
        island?.show()
        installStatusItem()
        if CommandLine.arguments.contains("--demo") { model.startDemoScrolling() }
    }

    private func startBridge() {
        let model = model
        let server = BridgeServer(
            onSnapshot: { snapshot in
                // Log the state only, never the goal text.
                NSLog("[island] snapshot: session=%@ mode=%@", snapshot.session == nil ? "none" : "active", snapshot.session?.mode.rawValue ?? "-")
                Task { @MainActor in model.apply(snapshot) }
            },
            onConnected: { connected in Task { @MainActor in model.connected = connected } })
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
        menu.addItem(withTitle: "Demo: +1 reel", action: #selector(demoPlusOne), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Demo: stop scrolling", action: #selector(demoStopScrolling), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Demo: messaging check-in", action: #selector(demoCheckin), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Wait a Second Island", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    @objc private func demoPlusOne() { model.demoNextVideo() }
    @objc private func demoStopScrolling() { model.stopDemoScrolling() }
    @objc private func demoCheckin() { model.demoCheckin() }
}
