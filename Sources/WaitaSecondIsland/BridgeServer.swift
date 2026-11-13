import Darwin
import Foundation
import IslandCore

/// Listens on the island socket for the native-messaging host. One host at a time: a new
/// connection replaces the old one (e.g. after Chrome restarts). All socket work runs on `queue`.
final class BridgeServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "WaitaSecondIsland.bridge")
    private let path: String
    private let onMessage: @Sendable (IslandMessage) -> Void
    private let onConnected: @Sendable (Bool) -> Void
    private var listenSource: DispatchSourceRead?
    private var client: (fd: Int32, source: DispatchSourceRead)?
    private var reader = FrameReader()

    init(path: String = Bridge.socketURL().path,
         onMessage: @escaping @Sendable (IslandMessage) -> Void,
         onConnected: @escaping @Sendable (Bool) -> Void) {
        self.path = path
        self.onMessage = onMessage
        self.onConnected = onConnected
    }

    func start() throws {
        let fd = try UnixSocket.listen(path: path)
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.accept(on: fd) }
        source.setCancelHandler { close(fd) }
        listenSource = source
        source.resume()
    }

    func send(_ command: IslandCommand) { sendPayload(command.json) }

    func sendPayload(_ payload: Data) {
        guard payload.count <= Frame.maxSize else { return }
        queue.async { [weak self] in
            guard let self, let fd = self.client?.fd else { return }
            if !UnixSocket.writeAll(fd, Frame.encode(payload)) { self.dropClient() }
        }
    }

    private func accept(on listenFD: Int32) {
        let fd = Darwin.accept(listenFD, nil, nil)
        guard fd >= 0 else { return }
        guard UnixSocket.peerIsSameUser(fd) else { close(fd); return }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        // One Chrome at a time, and the first one wins: replacing it would make two hosts (e.g. two
        // Chrome profiles) take turns forever. The newcomer backs off and retries until this one leaves.
        if client != nil { close(fd); return }
        reader = FrameReader()
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.readClient(fd) }
        source.setCancelHandler { close(fd) }
        client = (fd, source)
        source.resume()
        // Say which build this is first, so the extension can tell an outdated island apart.
        UnixSocket.writeAll(fd, Frame.encode(Bridge.hello))
        // Chrome may have sent snapshots while we weren't running: ask for the current one.
        UnixSocket.writeAll(fd, Frame.encode(IslandCommand.getSnapshot.json))
        onConnected(true)
    }

    private func readClient(_ fd: Int32) {
        guard client?.fd == fd else { return }
        guard let bytes = UnixSocket.readSome(fd) else { dropClient(); return }
        do {
            for frame in try reader.append(bytes) {
                if let message = IslandMessage.decode(frame) { onMessage(message) }
            }
        } catch {
            NSLog("[island] dropping host: \(error)")
            dropClient()
        }
    }

    private func dropClient() {
        guard let old = client else { return }
        client = nil
        old.source.cancel()
        onConnected(false)
    }
}
