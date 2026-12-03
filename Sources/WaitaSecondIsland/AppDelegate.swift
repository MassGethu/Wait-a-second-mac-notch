import AppKit
import IslandCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = IslandModel()
    private var hoverMenuItem: NSMenuItem?
    private var island: IslandPanelController?
    private var hydrationNotice: HydrationOverlayController?
    private var statusItem: NSStatusItem?
    private var clipboardRail: ClipboardRailController?
    private var bridge: BridgeServer?
    private lazy var recorder = UsageRecorder()
    /// Now playing, volume/brightness HUD, battery and quick toggles.
    private lazy var system = SystemServices()
    private lazy var stats = StatsModel(recorder: recorder) { [weak self] command in self?.bridge?.send(command) }
    private lazy var statsWindow = StatsWindowController(model: stats)

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.agent.finished = { [weak model] name in model?.flash(.agentDone(name), seconds: 4) }
        model.agent.attention = { [weak model] name in model?.flash(.agentInput(name), seconds: 8) }
        model.agent.listen()
        model.study.reminders.present = { [weak model] in model?.displayReminder($0) ?? false }
        model.study.reminders.respond = { [weak self] scope, id, action in
            guard let self else { return }
            let tracker = self.model.study
            while tracker.busy { try? await Task.sleep(for: .milliseconds(100)) }
            await tracker.refresh()
            guard tracker.authenticated, tracker.reminderScope == scope,
                  let item = tracker.agenda.first(where: { $0.id == id }) else {
                self.island?.openFromMenu()
                self.model.tab = .study
                return
            }
            switch action {
            case "later": await tracker.reminders.snooze(item)
            case "laterHour": await tracker.reminders.snooze(item, minutes: 60)
            case "done":
                await tracker.complete(item)
                if !tracker.message.isEmpty { self.island?.openFromMenu(); self.model.tab = .study }
            default: tracker.open(item)
            }
        }
        model.study.reminders.start()
        model.study.start()
        recorder.start()
        startBridge()
        model.openStats = { [weak self] in self?.statsWindow.show() }
        system.start(model: model)
        let controller = IslandPanelController(model: model)
        model.toggleIsland = { [weak controller] in controller?.toggleFromHeader() }
        model.clipboard.togglePanel = { [weak self] in
            guard let self else { return }
            if self.model.presentation(at: .now) == .special(.clipboard) {
                self.model.clipboard.closePanel()
            } else {
                self.openClipboard()
            }
        }
        model.clipboard.closePanel = { [weak model, weak controller] in
            guard let model, model.tab == .clipboard else { return }
            model.tab = .home
            controller?.dismiss()
        }
        model.clipboard.start()
        island = controller
        island?.show()
        let rail = ClipboardRailController(history: model.clipboard, anchor: { [weak controller] in
            guard let controller, let screen = controller.selectedScreen else { return nil }
            return (screen, controller.visibleIslandFrame)
        }, canShow: { [weak model] in
            guard let model else { return false }
            return model.allowsInterruptions && (!model.hovered || model.tab != .clipboard)
        })
        clipboardRail = rail
        rail.start()
        model.workspaces.requestKeyboard = { [weak controller] in controller?.openFromMenu() }
        model.workspaces.start { [weak model] in model?.canShowWorkspaceReminder(at: .now) ?? false }
        let hydrationNotice = HydrationOverlayController(reminders: model.hydration, screen: { [weak controller] in
            controller?.selectedScreen
        }, canShow: { [weak model] in model?.canShowHydration ?? false })
        self.hydrationNotice = hydrationNotice
        hydrationNotice.start()
        model.hydration.start { [weak model, weak controller] _ in
            model?.canShowHydration == true && controller?.selectedScreen != nil
        }
        installStatusItem()
        if CommandLine.arguments.contains("--stats") { statsWindow.show() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        system.stop()
        model.workspaces.stop()
        hydrationNotice?.stop()
        model.hydration.stop()
        model.clipboard.stop()
        clipboardRail?.stop()
        island?.stop()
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
                case .workspace(let message):
                    Task { @MainActor in model.workspaces.receive(message) }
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
                    model.workspaces.connected(connected)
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
        model.requestBrowserFocus = { [weak server] draft in
            if let data = draft.browserCommand { server?.sendPayload(data) }
        }
        model.workspaces.send = { [weak server] in server?.sendPayload($0) }
        model.workspaces.openExtension = { [weak model] in model?.send(.openPopup) }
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
        let openItem = menu.addItem(withTitle: "Open Island", action: #selector(openIsland), keyEquivalent: "o")
        openItem.target = self
        menu.addItem(withTitle: "Open Clipboard", action: #selector(openClipboard), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Show Recent Clips", action: #selector(showRecentClips), keyEquivalent: "").target = self
        let hover = menu.addItem(withTitle: "Expand on Hover", action: #selector(toggleHover), keyEquivalent: "")
        hover.target = self
        hover.state = island?.opensOnHover == true ? .on : .off
        hoverMenuItem = hover
        if let island {
            let appearance = NSMenu(title: "Appearance")
            for (index, setting) in [
                ("Prefer Notched Display", island.prefersNotchedDisplay),
                ("Reduce Motion", island.reducedMotion),
                ("Show Compact in Fullscreen", island.compactInFullscreen),
            ].enumerated() {
                let option = appearance.addItem(withTitle: setting.0, action: #selector(toggleAppearance(_:)), keyEquivalent: "")
                option.target = self
                option.tag = index
                option.state = setting.1 ? .on : .off
            }
            let appearanceItem = menu.addItem(withTitle: "Appearance", action: nil, keyEquivalent: "")
            appearanceItem.submenu = appearance
        }
        menu.addItem(model.hydration.menuItem())
        menu.addItem(withTitle: "Statistics & Insights…", action: #selector(showStats), keyEquivalent: "s").target = self
        if !system.keys.isInstalled {
            menu.addItem(withTitle: "Enable Media Key HUD…", action: #selector(enableMediaKeys), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Wait a Second Island", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    @objc private func openIsland() { island?.openFromMenu() }

    @objc private func openClipboard() {
        guard let island else { return }
        island.openFromMenu()
        if model.allowsInterruptions { model.tab = .clipboard }
    }

    @objc private func showRecentClips() {
        guard model.clipboard.monitoring, !model.clipboard.recentPasteboardEntries.isEmpty else {
            openClipboard()
            return
        }
        if model.hovered, model.tab == .clipboard { model.clipboard.closePanel() }
        clipboardRail?.reveal()
    }

    @objc private func toggleHover() {
        guard let island else { return }
        island.opensOnHover.toggle()
        hoverMenuItem?.state = island.opensOnHover ? .on : .off
    }
    @objc private func toggleAppearance(_ sender: NSMenuItem) {
        guard let island else { return }
        let enabled = sender.state != .on
        switch sender.tag {
        case 0:
            island.prefersNotchedDisplay = enabled
            clipboardRail?.refresh()
        case 1: island.reducedMotion = enabled
        case 2: island.compactInFullscreen = enabled
        default: return
        }
        sender.state = enabled ? .on : .off
    }
    @objc private func enableMediaKeys() { system.keys.requestAccess() }

    @objc private func showStats() { statsWindow.show() }
}
