import Foundation
import IslandCore
import Testing
@testable import WaitaSecondIsland

private func workspaceMessage(_ action: String, id: String? = nil, url: String = "https://example.test/topic#outline") throws -> ChromeWorkspaceMessage {
    var payload: [String: Any] = ["v": 1, "type": "WORKSPACE", "action": action]
    payload["id"] = id
    if action == "capture" || action == "recovery" {
        payload["windows"] = [["tabs": [["url": url, "title": "Example", "active": true, "pinned": false,
                                         "groupID": 1]],
                               "groups": [["id": 1, "title": "Research", "color": "blue", "collapsed": false]]]]
    }
    return try #require(ChromeWorkspaceMessage.decode(JSONSerialization.data(withJSONObject: payload)))
}

@MainActor
@Test func workspaceCloseRequiresSuccessfulOwnerOnlyCommit() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: "workspaces.json")
    let workspaces = ChromeWorkspaces(store: WorkspaceStore(url: url), defaults: nil)
    var actions: [[String: Any]] = []
    var storedAtCommit: [ChromeWorkspace] = []
    workspaces.send = { data in
        guard let command = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        actions.append(command)
        if command["action"] as? String == "commit" {
            storedAtCommit = WorkspaceStore(url: url).items
        }
    }
    workspaces.connected(true)
    workspaces.receive(try workspaceMessage("ready"))
    workspaces.capture(name: "Research", scope: .selected, close: true)
    let id = try #require(actions.last?["id"] as? String)
    #expect(actions.last?["action"] as? String == "capture")
    #expect(actions.last?["scope"] as? String == "selected")
    #expect(!FileManager.default.fileExists(atPath: url.path))
    workspaces.receive(try workspaceMessage("capture", id: UUID().uuidString))
    #expect(actions.last?["action"] as? String == "capture")
    workspaces.receive(try workspaceMessage("capture", id: id))
    #expect(actions.last?["action"] as? String == "commit")
    #expect(storedAtCommit.count == 1)
    #expect(storedAtCommit.first?.windows.first?.tabs.first?.url.fragment == "outline")
    #expect(storedAtCommit.first?.windows.first?.groups.first?.title == "Research")
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    workspaces.receive(try workspaceMessage("changed", id: id))
    #expect(workspaces.status?.contains("left open") == true)
    #expect(!workspaces.busy)
}

@MainActor
@Test func workspaceFailureLeavesChromeOpenAndPreservesUnreadableArchive() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: "workspaces.json")
    let original = Data("corrupt archive".utf8)
    try original.write(to: url)
    let workspaces = ChromeWorkspaces(store: WorkspaceStore(url: url), defaults: nil)
    var actions: [[String: Any]] = []
    workspaces.send = { data in
        if let command = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] { actions.append(command) }
    }
    workspaces.connected(true)
    workspaces.receive(try workspaceMessage("ready"))
    workspaces.capture(name: "Research", scope: .window, close: true)
    let id = try #require(actions.last?["id"] as? String)
    workspaces.receive(try workspaceMessage("capture", id: id))
    #expect(actions.last?["action"] as? String == "capture")
    #expect(workspaces.status?.contains("still open") == true)
    #expect(try Data(contentsOf: url) == original)
}

@MainActor
@Test func workspaceRecoveryIsOptInBoundedAndPromotable() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: "workspaces.json")
    let workspaces = ChromeWorkspaces(store: WorkspaceStore(url: url), defaults: nil)
    workspaces.connected(true)
    workspaces.receive(try workspaceMessage("ready"))
    workspaces.receive(try workspaceMessage("recovery"))
    #expect(workspaces.store.items.isEmpty)
    workspaces.enableAutoSnapshots(true)
    for number in 1...5 {
        let message = try workspaceMessage("recovery", url: "https://example.test/topic#\(number)")
        workspaces.receive(message)
        workspaces.receive(message)
    }
    #expect(workspaces.store.items.count == 3)
    var kept = try #require(workspaces.store.items.last)
    kept.name = "Kept research"
    kept.source = .saved
    kept.reminder = Date().addingTimeInterval(900)
    #expect(workspaces.store.edit(kept))
    workspaces.receive(try workspaceMessage("recovery"))
    let persisted = WorkspaceStore(url: url).items
    #expect(persisted.contains(kept))
    #expect(persisted.count(where: { $0.source == .recovery }) <= 3)
}

@Test func workspaceMessageRejectsUnsafeSchemesAndURLCredentials() throws {
    for value in ["file:///etc/passwd", "https://name:password@example.test", "javascript:void(0)", "chrome://settings"] {
        let envelope = ["v": 1, "type": "WORKSPACE", "action": "recovery",
                        "windows": [["groups": [], "tabs": [["url": value, "title": "", "pinned": false, "active": true]]]]] as [String: Any]
        #expect(ChromeWorkspaceMessage.decode(try JSONSerialization.data(withJSONObject: envelope)) == nil)
    }
}
