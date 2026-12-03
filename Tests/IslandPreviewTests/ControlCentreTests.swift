import Foundation
import Darwin
import Testing
import IslandCore
@testable import WaitaSecondIsland

@MainActor
@Test func keepAwakeTracksDurableStateAndDoesNotRestoreOnAppExit() async throws {
    var record: SleepOverrideRecord?
    var operations: [Bool] = []
    let controller = KeepAwakeController(managesDisplay: false, change: { seconds, stop in
        operations.append(stop)
        record = stop ? nil : SleepOverrideRecord(original: false,
            deadline: seconds.map { Date.now + Double($0) }, bootTime: 1, phase: .active)
    }, status: { record })
    controller.start(seconds: 60)
    #expect(controller.busy)
    // Extra clicks while authentication is in flight cannot queue more privileged commands.
    controller.start(seconds: 120)
    while controller.busy { await Task.yield() }
    #expect(controller.state.isOn)
    controller.shutdown()
    #expect(operations == [false])
    #expect(record != nil)
    controller.stop()
    while controller.busy { await Task.yield() }
    #expect(controller.state == .off)
    #expect(operations == [false, true])
}

@MainActor
@Test func keepAwakeFailedRestoreNeverClaimsOff() async {
    enum Failure: Error { case denied }
    let record = SleepOverrideRecord(original: false, deadline: nil, bootTime: 1, phase: .active)
    let controller = KeepAwakeController(managesDisplay: false, change: { _, _ in throw Failure.denied }, status: { record })
    controller.stop()
    while controller.busy { await Task.yield() }
    #expect(controller.state.isOn)
    #expect(controller.errorMessage != nil)
}

@Test func keepAwakeInstallerLoadsRecoveryBeforeChangingSleep() throws {
    let source = "/tmp/Someone's App $(touch forbidden)/island-keep-awake"
    let script = try SleepOverrideService.installer(source: source, seconds: 60, stop: false)
    #expect(script.contains(SleepOverrideService.shellQuote(source)))
    #expect(script.contains("-L \"$d\""))
    #expect(script.range(of: "bootstrap system")!.lowerBound < script.range(of: "\"$h\" start 60")!.lowerBound)
    #expect(!script.contains("sudo"))
    #expect(throws: (any Error).self) {
        try SleepOverrideService.installer(source: source, seconds: -1, stop: false)
    }
}

@Test func keepAwakeInstallerAndAuthorizationScriptsCompileWithoutExecuting() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let installer = try SleepOverrideService.installer(source: "/tmp/An App's Helper", seconds: 60, stop: false)
    let shell = directory.appendingPathComponent("install.sh")
    try installer.write(to: shell, atomically: true, encoding: .utf8)
    let apple = directory.appendingPathComponent("authorize.applescript")
    try ("do shell script " + SleepOverrideService.appleScriptLiteral(installer) + " with administrator privileges")
        .write(to: apple, atomically: true, encoding: .utf8)
    for (executable, arguments) in [
        ("/bin/sh", ["-n", shell.path]),
        ("/usr/bin/osacompile", ["-o", directory.appendingPathComponent("authorize.scpt").path, apple.path])
    ] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }
}

@Test func keepAwakePmsetChildRetainsRecoveryLockWhenParentDescriptorCloses() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let parent = open(file.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
    #expect(parent >= 0)
    guard parent >= 0 else { return }
    guard flock(parent, LOCK_EX) == 0 else { close(parent); Issue.record("Could not acquire test lock"); return }
    let child = Process()
    child.executableURL = URL(fileURLWithPath: "/bin/sleep")
    child.arguments = ["5"]
    child.standardInput = FileHandle(fileDescriptor: parent, closeOnDealloc: false)
    do { try child.run() } catch { close(parent); throw error }
    close(parent) // Simulates the helper dying while its pmset child still runs.
    let recovery = open(file.path, O_RDWR)
    #expect(recovery >= 0)
    guard recovery >= 0 else { child.terminate(); child.waitUntilExit(); return }
    defer { close(recovery) }
    #expect(flock(recovery, LOCK_EX | LOCK_NB) == -1)
    #expect(errno == EWOULDBLOCK)
    child.terminate()
    child.waitUntilExit()
    #expect(flock(recovery, LOCK_EX | LOCK_NB) == 0)
}
