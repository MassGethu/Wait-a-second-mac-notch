import IslandCore
import SwiftUI

struct FocusDraft {
    let topic: String
    let minutes: Int
    let mode: FocusMode

    var cleanTopic: String { topic.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isValid: Bool { (1...120).contains(cleanTopic.utf16.count) && (1...480).contains(minutes) }

    var browserCommand: Data? {
        guard isValid else { return nil }
        return try? JSONSerialization.data(withJSONObject: [
            "v": Bridge.protocolVersion, "type": "COMMAND", "command": "START_SESSION",
            "topic": cleanTopic, "minutes": minutes, "mode": mode.rawValue,
        ])
    }
}
