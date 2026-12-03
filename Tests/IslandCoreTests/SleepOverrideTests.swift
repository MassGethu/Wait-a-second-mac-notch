import Foundation
import Testing
@testable import IslandCore

private final class PowerHarness {
    var record: SleepOverrideRecord?
    var disabled = false
    var boot: Int64 = 1
    var now = Date(timeIntervalSince1970: 1_000)
    var writes: [Bool] = []
    var failSetting = false
    var failSavingActive = false
    var lieAboutSetting = false
    var engine: SleepOverrideEngine {
        SleepOverrideEngine(load: { self.record }, save: { value in
            if self.failSavingActive && value.phase == .active { throw Failure.simulated }
            self.record = value
        }, remove: { self.record = nil }, readDisabled: { self.disabled }, setDisabled: { value in
            // The original setting must already be durable whenever we alter power settings.
            #expect(self.record != nil)
            self.writes.append(value)
            if self.failSetting { throw Failure.simulated }
            if !self.lieAboutSetting { self.disabled = value }
        }, now: { self.now }, bootTime: { self.boot })
    }
    enum Failure: Error { case simulated }
}

@Test func sleepOverrideRestoresBothOriginalValuesAtExpiry() throws {
    for original in [false, true] {
        let power = PowerHarness()
        power.disabled = original
        try power.engine.start(seconds: 60)
        #expect(power.disabled)
        #expect(power.record?.original == original)
        power.now += 59
        try power.engine.recover()
        #expect(power.record != nil)
        power.now += 1
        try power.engine.recover()
        #expect(power.disabled == original)
        #expect(power.record == nil)
    }
}

@Test func sleepOverrideRestartEndsTimedAndIndefiniteSessions() throws {
    for duration: Int? in [60, nil] {
        let power = PowerHarness()
        try power.engine.start(seconds: duration)
        power.boot = 2
        // Recovery uses no app process or in-memory timer.
        try power.engine.recover()
        #expect(!power.disabled)
        #expect(power.record == nil)
    }
}

@Test func sleepOverridePreservesOriginalWhenChangingDuration() throws {
    let power = PowerHarness()
    try power.engine.start(seconds: 60)
    power.now += 10
    try power.engine.start(seconds: 120)
    #expect(power.record?.original == false)
    #expect(power.record?.deadline == power.now + 120)
    #expect(power.writes == [true])
    try power.engine.stop()
    #expect(!power.disabled)
    #expect(power.record == nil)
}

@Test func sleepOverrideRecoversAnInterruptedStartAndRetriesFailedRestoration() throws {
    let power = PowerHarness()
    // Simulate a crash between disabling sleep and committing the active phase.
    power.record = SleepOverrideRecord(original: false, deadline: power.now + 60,
                                       bootTime: 1, phase: .preparing)
    power.disabled = true
    power.failSetting = true
    #expect(throws: (any Error).self) { try power.engine.recover() }
    #expect(power.record != nil)
    power.failSetting = false
    try power.engine.recover()
    #expect(power.record == nil)
    #expect(!power.disabled)
}

@Test func sleepOverrideRollsBackFailedCommitAndVerifiesCommands() throws {
    let power = PowerHarness()
    power.failSavingActive = true
    #expect(throws: (any Error).self) { try power.engine.start(seconds: 60) }
    #expect(!power.disabled)
    #expect(power.record == nil)

    power.failSavingActive = false
    try power.engine.start(seconds: 60)
    power.lieAboutSetting = true
    #expect(throws: (any Error).self) { try power.engine.stop() }
    #expect(power.record != nil) // Never discard the recovery record on false success.
}

@Test func sleepOverrideParsesGlobalSettingAndFailsClosed() throws {
    #expect(try !SleepOverrideEngine.parseDisabled("System-wide power settings:\nCurrently in use:\n sleep 0\n"))
    #expect(try SleepOverrideEngine.parseDisabled("System-wide power settings:\n SleepDisabled 1\n"))
    #expect(try !SleepOverrideEngine.parseDisabled("System-wide power settings:\n SleepDisabled 0\n"))
    for invalid in ["", "SleepDisabled 1", "System-wide power settings:\n SleepDisabled 2",
                    "System-wide power settings:\n SleepDisabled 1\n SleepDisabled 0"] {
        #expect(throws: (any Error).self) { try SleepOverrideEngine.parseDisabled(invalid) }
    }
    let power = PowerHarness()
    #expect(throws: (any Error).self) { try power.engine.start(seconds: 0) }
    #expect(power.record == nil)
}

@Test func sleepOverrideJournalSurvivesASeparateEngineAndFailedEarlyStop() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let journal = directory.appendingPathComponent("session.json")
    let power = PowerHarness()
    func engine() -> SleepOverrideEngine {
        var engine = power.engine
        engine.load = {
            guard FileManager.default.fileExists(atPath: journal.path) else { return nil }
            return try JSONDecoder().decode(SleepOverrideRecord.self, from: Data(contentsOf: journal))
        }
        engine.save = { record in
            try JSONEncoder().encode(record).write(to: journal, options: .atomic)
            power.record = record
        }
        engine.remove = {
            try FileManager.default.removeItem(at: journal)
            power.record = nil
        }
        return engine
    }
    try engine().start(seconds: 60)
    power.failSetting = true
    #expect(throws: (any Error).self) { try engine().stop() }
    let persisted = try JSONDecoder().decode(SleepOverrideRecord.self, from: Data(contentsOf: journal))
    #expect(persisted.phase == .restoring)
    power.failSetting = false
    // Re-created service reads only disk; no time has passed and the early stop still recovers.
    try engine().recover()
    #expect(!power.disabled)
    #expect(!FileManager.default.fileExists(atPath: journal.path))
}
