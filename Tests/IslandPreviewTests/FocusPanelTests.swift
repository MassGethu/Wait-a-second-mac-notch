import Foundation
import IslandCore
import Testing
@testable import WaitaSecondIsland

@Test func focusDraftValidatesAndUsesExistingChromeCommand() throws {
    let draft = FocusDraft(topic: "  Study proofs\n", minutes: 25, mode: .strict)
    let data = try #require(draft.browserCommand)
    let command = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(command["topic"] as? String == "Study proofs")
    #expect(command["command"] as? String == "START_SESSION")
    #expect(command["mode"] as? String == "STRICT")
    #expect(command["minutes"] as? Int == 25)
    for (topic, minutes) in [(" ", 25), (String(repeating: "a", count: 121), 25), ("Read", 0), ("Read", 481)] {
        #expect(FocusDraft(topic: topic, minutes: minutes, mode: .light).browserCommand == nil)
    }
}
