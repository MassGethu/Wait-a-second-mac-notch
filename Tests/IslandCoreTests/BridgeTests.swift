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
         "session":{"topic":"Study DBMS","mode":"STRICT","status":"PAUSED","plannedDurationMinutes":30,
                    "startTimestamp":1762765000000,"accumulatedPausedTime":0,"pauseTimestamp":1762765100000},
         "quickStart":{"topic":"Study DBMS","minutes":25,"mode":"LIGHT"}}
        """#
        let snap = try #require(IslandSnapshot.decode(Data(json.utf8)))
        #expect(snap.session?.mode == .strict)
        #expect(snap.session?.status == .paused)
        #expect(snap.session?.remainingMs(at: 1_762_765_999_000) == Int64(30 * 60_000 - 100_000))
        #expect(snap.quickStart?.minutes == 25)
        #expect(snap.trackingEnabled == nil, "older extensions don't send it")

        let idle = try #require(IslandSnapshot.decode(Data(#"{"v":1,"type":"SNAPSHOT","sentAt":1,"session":null,"quickStart":null}"#.utf8)))
        #expect(idle.session == nil)
        #expect(IslandSnapshot.decode(Data(#"{"v":2,"type":"SNAPSHOT","sentAt":1,"session":null}"#.utf8)) == nil)
        #expect(IslandSnapshot.decode(Data("not json".utf8)) == nil)
    }

    @Test func commandsMatchTheExtensionParser() throws {
        let object = try #require(JSONSerialization.jsonObject(with: IslandCommand.extend.json) as? [String: Any])
        #expect(object["v"] as? Int == 1)
        #expect(object["type"] as? String == "COMMAND")
        #expect(object["command"] as? String == "EXTEND")
        #expect(Set(IslandCommand.allCases.map(\.rawValue)) ==
                ["PAUSE", "RESUME", "END", "EXTEND", "QUICK_START", "OPEN_POPUP", "GET_SNAPSHOT", "ENABLE_TRACKING"])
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
        #expect(UnixSocket.writeAll(client, Frame.encode(IslandCommand.pause.json)))
        var reader = FrameReader()
        let frames = try reader.append(try #require(UnixSocket.readSome(accepted)))
        #expect(frames == [IslandCommand.pause.json])
    }
}
