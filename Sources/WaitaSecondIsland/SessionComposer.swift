import AppKit
import IslandCore

@MainActor
enum SessionComposer {
    static func present(local: Bool, start: (String, Int, String) -> Void) {
        let dialog = NSAlert()
        dialog.messageText = local ? "New Mac focus timer" : "New focus session"
        dialog.informativeText = local ? "This timer runs on your Mac. Connect the extension for browser distraction controls." : "Choose a goal, duration and focus mode."
        dialog.addButton(withTitle: local ? "Start timer" : "Start session")
        dialog.addButton(withTitle: "Cancel")
        let goal = NSTextField(string: "")
        goal.placeholderString = "What are you working on?"
        let minutes = NSTextField(string: "25")
        let mode = NSPopUpButton()
        mode.isHidden = local
        mode.addItems(withTitles: ["Light", "Strict"])
        let options = NSStackView(views: [minutes, NSTextField(labelWithString: "minutes"), mode])
        let fields = NSStackView(views: [goal, options])
        fields.orientation = .vertical
        fields.alignment = .leading
        fields.frame.size = NSSize(width: 300, height: 62)
        goal.widthAnchor.constraint(equalToConstant: 300).isActive = true
        minutes.widthAnchor.constraint(equalToConstant: 48).isActive = true
        dialog.accessoryView = fields
        dialog.window.initialFirstResponder = goal
        NSApp.activate()
        while dialog.runModal() == .alertFirstButtonReturn {
            let topic = goal.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !topic.isEmpty, topic.utf16.count <= 120, let duration = Int(minutes.stringValue), (1...480).contains(duration) {
                start(topic, duration, mode.indexOfSelectedItem == 0 ? "LIGHT" : "STRICT")
                return
            }
            dialog.informativeText = "Enter a goal up to 120 characters and a duration from 1 to 480 minutes."
        }
    }
}
