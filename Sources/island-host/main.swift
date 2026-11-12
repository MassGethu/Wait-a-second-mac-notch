// Native-messaging host. Chrome starts this process when the extension calls
// chrome.runtime.connectNative("com.waitasecond.island") and talks to it over stdin/stdout.
// It relays whole frames between Chrome and the running island app's Unix socket.
//
// stdout is reserved for frames to Chrome: log only to stderr (Chrome writes it to its log).
import Darwin
import Foundation
import IslandCore

signal(SIGPIPE, SIG_IGN)
setvbuf(stdout, nil, _IONBF, 0)

func log(_ message: String) { FileHandle.standardError.write(Data("[island-host] \(message)\n".utf8)) }

let socketPath = Bridge.socketURL().path
let lock = NSLock()
nonisolated(unsafe) var appSocket: Int32 = -1

func currentSocket() -> Int32 { lock.withLock { appSocket } }

/// This executable lives at WaitaSecondIsland.app/Contents/MacOS/island-host.
func launchApp() {
    let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
    let bundle = exe.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    guard bundle.pathExtension == "app" else { log("not inside an .app; start the island yourself"); return }
    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = ["-g", bundle.path] // -g: don't bring anything to the front
    do { try open.run() } catch { log("could not launch the island: \(error)") }
}

/// Socket → Chrome. Reconnects if the app quits and comes back; never relaunches it after the first time.
func socketLoop() {
    var launched = false
    var refusals = 0
    while true {
        guard let fd = try? UnixSocket.connect(path: socketPath) else {
            if !launched { launched = true; launchApp() }
            usleep(500_000)
            continue
        }
        let connectedAt = Date()
        lock.withLock { appSocket = fd }
        var reader = FrameReader()
        while let bytes = UnixSocket.readSome(fd) {
            guard let frames = try? reader.append(bytes) else { log("bad frame from app"); break }
            for frame in frames where !UnixSocket.writeAll(STDOUT_FILENO, Frame.encode(frame)) { exit(0) }
        }
        lock.withLock { appSocket = -1 }
        close(fd)
        // Closed straight away: the app already has another host (another Chrome profile). Back off.
        if Date().timeIntervalSince(connectedAt) < 2 {
            usleep(useconds_t(Bridge.reconnectDelay(attempt: refusals) * 1_000_000))
            refusals += 1
        } else {
            refusals = 0
        }
    }
}

Thread.detachNewThread(socketLoop)

// Chrome → socket. Chrome closes stdin when the port disconnects: then we are done.
var chromeReader = FrameReader()
while let bytes = UnixSocket.readSome(STDIN_FILENO) {
    guard let frames = try? chromeReader.append(bytes) else { log("bad frame from Chrome"); exit(1) }
    let fd = currentSocket()
    guard fd >= 0 else { continue } // App not running: drop; the app asks for a fresh snapshot on connect.
    for frame in frames { UnixSocket.writeAll(fd, Frame.encode(frame)) }
}
exit(0)
