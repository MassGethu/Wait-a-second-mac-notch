import Darwin
import Foundation
import IslandCore

// Installed as a root-owned copy. Never execute a user-writable app as root from launchd.
let directory = URL(fileURLWithPath: "/Library/Application Support/WaitaSecondIsland-KeepAwake")
let journal = directory.appendingPathComponent("session.json")
let arguments = Array(CommandLine.arguments.dropFirst())

func bootTime() throws -> Int64 {
    var value = timeval()
    var size = MemoryLayout<timeval>.size
    guard sysctlbyname("kern.boottime", &value, &size, nil, 0) == 0 else {
        throw SleepOverrideEngine.Failure.verification
    }
    return Int64(value.tv_sec)
}

func pmset(_ arguments: [String], lock: Int32) throws -> String {
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
    process.arguments = arguments
    // The pmset child retains the same kernel lock via stdin. If this helper is killed
    // mid-command, recovery cannot race a still-running child that might re-disable sleep.
    process.standardInput = FileHandle(fileDescriptor: lock, closeOnDealloc: false)
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0, let result = String(data: data, encoding: .utf8) else {
        throw SleepOverrideEngine.Failure.verification
    }
    return result
}

func syncDirectory() throws {
    let fd = open(directory.path, O_RDONLY | O_NOFOLLOW)
    guard fd >= 0 else { throw SleepOverrideEngine.Failure.verification }
    defer { close(fd) }
    guard fsync(fd) == 0 else { throw SleepOverrideEngine.Failure.verification }
}

func load() throws -> SleepOverrideRecord? {
    guard FileManager.default.fileExists(atPath: journal.path) else { return nil }
    return try JSONDecoder().decode(SleepOverrideRecord.self, from: Data(contentsOf: journal))
}

do {
    if arguments == ["status"] {
        if var record = try load() {
            if try record.needsRecovery(now: .now, bootTime: bootTime()) { record.phase = .restoring }
            // Return the journal even during recovery; the UI must not claim restoration succeeded.
            let data = try JSONEncoder().encode(record)
            FileHandle.standardOutput.write(data)
        } else {
            print("null")
        }
        exit(0)
    }
    guard geteuid() == 0 else { throw SleepOverrideEngine.Failure.verification }
    // Persistent inode + kernel lock: automatically released after a crash, never a stale PID lock.
    let fd = open(directory.appendingPathComponent("transaction.lock").path,
                  O_CREAT | O_RDWR | O_NOFOLLOW, S_IRUSR | S_IWUSR)
    guard fd >= 0 else { throw SleepOverrideEngine.Failure.verification }
    defer { close(fd) }
    guard flock(fd, LOCK_EX) == 0 else { throw SleepOverrideEngine.Failure.verification }
    let engine = SleepOverrideEngine(load: load, save: { record in
        let data = try JSONEncoder().encode(record)
        try data.write(to: journal, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: journal.path)
        // F_FULLFSYNC makes the recovery record durable before pmset is allowed to mutate anything.
        let file = open(journal.path, O_RDWR | O_NOFOLLOW)
        guard file >= 0 else { throw SleepOverrideEngine.Failure.verification }
        defer { close(file) }
        try syncDirectory()
        guard fcntl(file, F_FULLFSYNC) == 0 else { throw SleepOverrideEngine.Failure.verification }
        sync()
    }, remove: {
        try FileManager.default.removeItem(at: journal)
        try syncDirectory()
        sync()
    }, readDisabled: {
        try SleepOverrideEngine.parseDisabled(pmset(["-g"], lock: fd))
    }, setDisabled: { value in
        _ = try pmset(["-a", "disablesleep", value ? "1" : "0"], lock: fd)
    }, bootTime: bootTime)
    switch arguments.first {
    case "start":
        guard arguments.count == 2, let seconds = Int(arguments[1]), seconds == 0 || (1...7_200).contains(seconds)
        else { throw SleepOverrideEngine.Failure.invalidDuration }
        try engine.start(seconds: seconds == 0 ? nil : seconds)
    case "stop" where arguments.count == 1: try engine.stop()
    case "recover" where arguments.count == 1: try engine.recover()
    default: throw SleepOverrideEngine.Failure.verification
    }
} catch {
    // No account data, commands, or system output in logs.
    FileHandle.standardError.write(Data("Keep Awake operation failed; recovery journal retained if present.\n".utf8))
    exit(1)
}
