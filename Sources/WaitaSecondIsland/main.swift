import AppKit

// A menu-bar ("accessory") app: no Dock icon, no main window. Info.plist sets LSUIElement too.
MainActor.assumeIsolated {
    if CommandLine.arguments.dropFirst().first == "--agent-event" {
        exit(AgentActivity.post(Array(CommandLine.arguments.dropFirst(2))) ? 0 : 2)
    }
    let app = NSApplication.shared
    if let index = CommandLine.arguments.firstIndex(of: "--render-island") {
        guard CommandLine.arguments.indices.contains(index + 1) else {
            NSLog("Expected an output folder after --render-island")
            exit(2)
        }
        do {
            try IslandPreview.export(to: URL(fileURLWithPath: CommandLine.arguments[index + 1], isDirectory: true))
            exit(0)
        } catch {
            NSLog("Island preview export failed: %@", error.localizedDescription)
            exit(1)
        }
    }
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
