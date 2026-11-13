import Darwin
import Foundation
import Testing
@testable import IslandCore

@Suite struct BridgeTests {
    @Test func framesRoundTripThroughPartialReads() throws {
        let a = Data(#"{"a":1}"#.utf8), b = Data(#"{"b":"two"}"#.utf8)
        let stream = Frame.encode(a) + Frame.encode(b)
        var reader = FrameReader()
        var out: [Data] = []
        for byte in stream { out += try reader.append(Data([byte])) }   // worst case: one byte at a time
        #expect(out == [a, b])
        var whole = FrameReader()
        #expect(try whole.append(stream) == [a, b])
    }

    @Test func decodesAiRequestsAndBuildsResults() throws {
        let json = #"{"v":1,"type":"AI_REQUEST","id":"r1","system":"Answer with one word.","user":"Is this YES?"}"#
        guard case .aiRequest(let request)? = IslandMessage.decode(Data(json.utf8)) else { Issue.record("not decoded"); return }
        #expect(request.id == "r1")
        let reply = try #require(JSONSerialization.jsonObject(with: request.result("YES")) as? [String: Any])
        #expect(reply["type"] as? String == "AI_RESULT" && reply["id"] as? String == "r1" && reply["text"] as? String == "YES")
        let none = try #require(JSONSerialization.jsonObject(with: request.result(nil)) as? [String: Any])
        #expect(none["text"] is NSNull)
        let long = String(repeating: "a", count: AiRequest.maxPromptLength + 1)
        #expect(AiRequest.decode(Data(#"{"v":1,"type":"AI_REQUEST","id":"r2","system":"","user":"\#(long)"}"#.utf8)) == nil)
        #expect(AiRequest.decode(Data(#"{"v":1,"type":"AI_REQUEST","id":"","system":"","user":"x"}"#.utf8)) == nil)
    }

    @Test func lengthIsLittleEndian() {
        #expect([UInt8](Frame.encode(Data([0x41]))) == [1, 0, 0, 0, 0x41])
    }

    @Test func rejectsOversizedFrames() {
        var reader = FrameReader()
        var length = UInt32(Frame.maxSize + 1).littleEndian
        #expect(throws: FrameReader.Failure.tooLarge(Frame.maxSize + 1)) {
            try reader.append(Data(bytes: &length, count: 4))
        }
    }

    /// The exact shape `islandSnapshot()` produces in the extension.
    @Test func decodesExtensionSnapshot() throws {
        let json = #"""
        {"v":1,"type":"SNAPSHOT","sentAt":1762765200000,
         "session":{"topic":"Study DBMS","mode":"STRICT","plannedDurationMinutes":30,
                    "startTimestamp":1762765000000,"accumulatedPausedTime":100000},
         "quickStart":{"topic":"Study DBMS","minutes":25,"mode":"LIGHT"}}
        """#
        let snap = try #require(IslandSnapshot.decode(Data(json.utf8)))
        #expect(snap.session?.mode == .strict)
        #expect(snap.session?.remainingMs(at: 1_762_765_999_000) == Int64(30 * 60_000 - 899_000))
        // An older extension still sending "status"/"pauseTimestamp" decodes too: unknown keys are ignored.
        let legacy = json.replacingOccurrences(of: #""mode":"STRICT","#, with: #""mode":"STRICT","status":"ACTIVE","pauseTimestamp":1,"#)
        #expect(IslandSnapshot.decode(Data(legacy.utf8))?.session == snap.session)
        #expect(snap.quickStart?.minutes == 25)
        #expect(snap.trackingEnabled == nil, "older extensions don't send it")
        #expect(snap.dmCheckin == nil)

        let idle = try #require(IslandSnapshot.decode(Data(#"{"v":1,"type":"SNAPSHOT","sentAt":1,"session":null,"quickStart":null}"#.utf8)))
        #expect(idle.session == nil)
        #expect(IslandSnapshot.decode(Data(#"{"v":2,"type":"SNAPSHOT","sentAt":1,"session":null}"#.utf8)) == nil)
        #expect(IslandSnapshot.decode(Data("not json".utf8)) == nil)
    }

    /// `islandSnapshot()` with a messaging check-in waiting in a visible tab.
    @Test func decodesCheckin() throws {
        let json = #"{"v":1,"type":"SNAPSHOT","sentAt":1,"session":null,"quickStart":null,"quietUntil":null,"trackingEnabled":false,"doomscroll":null,"dmCheckin":{"minutes":10}}"#
        #expect(IslandSnapshot.decode(Data(json.utf8))?.dmCheckin == .init(minutes: 10))
        let none = json.replacingOccurrences(of: #"{"minutes":10}"#, with: "null")
        #expect(IslandSnapshot.decode(Data(none.utf8))?.dmCheckin == nil)
    }

    func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")))
    }

    /// JSON produced by the extension's own islandSnapshot()/islandStats() (scripts/islandFixtures.ts there).
    @Test func decodesTheExtensionsCurrentMessages() throws {
        guard case .snapshot(let snap)? = IslandMessage.decode(try fixture("snapshot")) else { Issue.record("snapshot"); return }
        #expect(snap.today == .init(focusMinutes: 1, attempts: 1, redirects: 0, reels: 1, shorts: 0))
        #expect(snap.nextSchedule?.name == "Deep Work" && snap.nextSchedule?.mode == .strict)
        #expect(snap.scheduled?.skipUntil == snap.session!.startTimestamp + 5 * 60_000)
        #expect(snap.intervention?.siteName == "Instagram" && snap.intervention?.resetting == false)
        #expect(snap.dmCheckin?.minutes == 10)
        guard case .stats(let stats)? = IslandMessage.decode(try fixture("stats")) else { Issue.record("stats"); return }
        #expect(stats.days.count == 30)
        #expect(stats.days.last?.attempts == 1 && stats.days.last?.pulls == ["INSTAGRAM/REELS": 1])
        #expect(stats.days.last?.reels.videos == 1 && stats.days.last?.scrollHours[9] == 1)
        #expect(stats.goal == "Deep Work" && stats.focusRanges.count == 1)
        #expect(!(String(data: try fixture("stats"), encoding: .utf8)!.contains("\"url\"")))
    }

    @Test func socketOverrideAndReconnectBackoff() {
        #expect(Bridge.socketURL(home: URL(fileURLWithPath: "/Users/x"), environment: [:]).path
                == "/Users/x/Library/Application Support/WaitaSecondIsland/island.sock")
        #expect(Bridge.socketURL(environment: ["WAIT_A_SECOND_ISLAND_SOCKET": "/tmp/t.sock"]).path == "/tmp/t.sock")
        #expect(Bridge.socketURL(home: URL(fileURLWithPath: "/Users/x"), environment: ["WAIT_A_SECOND_ISLAND_SOCKET": "relative"]).path.hasSuffix("island.sock"))
        #expect((0...6).map(Bridge.reconnectDelay) == [1, 2, 4, 8, 16, 30, 30])
    }

    @Test func commandsMatchTheExtensionParser() throws {
        let object = try #require(JSONSerialization.jsonObject(with: IslandCommand.extend.json) as? [String: Any])
        #expect(object["v"] as? Int == 1)
        #expect(object["type"] as? String == "COMMAND")
        #expect(object["command"] as? String == "EXTEND")
        #expect(Set(IslandCommand.allCases.map(\.rawValue)) ==
                ["END", "EXTEND", "QUICK_START", "OPEN_POPUP", "GET_SNAPSHOT", "ENABLE_TRACKING",
                 "DM_WORK", "DM_RETURN", "SKIP_SCHEDULED", "GET_STATS"])
    }

    @Test func socketRoundTripAndOwnerOnlyPermissions() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "was-\(getpid())-\(Int.random(in: 0..<1_000_000))")
        let path = dir.appending(path: "s.sock").path
        defer { try? FileManager.default.removeItem(at: dir) }
        let server = try UnixSocket.listen(path: path)
        defer { close(server) }
        let attributes = try FileManager.default.attributesOfItem(atPath: dir.path)
        #expect((attributes[.posixPermissions] as? Int) == 0o700)

        let client = try UnixSocket.connect(path: path)
        defer { close(client) }
        let accepted = accept(server, nil, nil)
        defer { close(accepted) }
        #expect(UnixSocket.peerIsSameUser(accepted))
        #expect(UnixSocket.writeAll(client, Frame.encode(IslandCommand.extend.json)))
        var reader = FrameReader()
        let frames = try reader.append(try #require(UnixSocket.readSome(accepted)))
        #expect(frames == [IslandCommand.extend.json])
    }
}


@Test func decodesCombinedActivityAndScopesSharedCommands() throws {
    let payload = Data(#"{"v":1,"type":"SYNC_STATS","summary":{"focusMs":300000,"attempts":2,"redirects":1,"reels":4,"shorts":0,"devices":[{"source":"android","dates":["2026-11-12"],"attempts":2,"redirects":1,"reels":4,"shorts":0,"permissionMissing":false,"screenMs":420000,"apps":[{"name":"App","ms":420000,"opens":2}]}]}}"#.utf8)
    guard case .combinedStats(let summary)? = IslandMessage.decode(payload) else { Issue.record("Expected combined activity"); return }
    #expect(summary?.focusMs == 300_000)
    #expect(summary?.devices.first?.apps.first?.opens == 2)
    #expect(IslandMessage.decode(Data(#"{"v":1,"type":"REQUEST_MAC_ACTIVITY"}"#.utf8)) == .requestMacActivity)
    #expect(IslandMessage.decode(Data(#"{"v":1,"type":"SYNC_STATS","summary":null}"#.utf8)) == .combinedStats(nil))
    let command = try #require(JSONSerialization.jsonObject(with: IslandCommand.extend.json(sessionID: "session-a")) as? [String: Any])
    #expect(command["sessionId"] as? String == "session-a")
}

@Test func helloAnnouncesTheBuild() throws {
    let hello = try #require(JSONSerialization.jsonObject(with: Bridge.hello) as? [String: Any])
    #expect(hello["v"] as? Int == Bridge.protocolVersion)
    #expect(hello["type"] as? String == "HELLO")
    #expect(hello["build"] as? Int == Bridge.build)
    #expect(Bridge.build >= 2, "builds that answer MAC_ACTIVITY start at 2")
}
