import AppKit

// A menu-bar ("accessory") app: no Dock icon, no main window. Info.plist sets LSUIElement too.
MainActor.assumeIsolated {
    if CommandLine.arguments.dropFirst().first == "--agent-event" {
        exit(AgentActivity.post(Array(CommandLine.arguments.dropFirst(2))) ? 0 : 2)
    }
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
