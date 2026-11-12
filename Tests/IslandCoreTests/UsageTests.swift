import Foundation
import Testing
@testable import IslandCore

/// Ports of the phone's `UsageAggregatorTest`, plus the Mac-only storage rules.
@Suite struct UsageTests {
    let days: Days = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return Days(calendar: c)
    }()
    let day = "2026-11-10"
    let min: Int64 = 60_000

    func at(_ hour: Int, _ minute: Int = 0, _ key: String? = nil) -> Int64 {
        days.calendar.date(byAdding: DateComponents(hour: hour, minute: minute), to: days.start(key ?? day)!)!.epochMs
    }
    func resume(_ t: Int64, _ app: String) -> UsageEvent { UsageEvent(time: t, app: app, type: .appResumed) }
    func run(_ events: [UsageEvent], now: Int64? = nil, from: String? = nil, until: String? = nil,
             focus: [ClosedRange<Int64>] = []) -> [String: MacDay] {
        UsageAggregator.aggregate(events, from: from ?? day, until: until ?? day, nowMs: now ?? at(23, 59), days: days,
                                  excluded: ["com.apple.loginwindow"], focus: focus)
    }

    @Test func foregroundTimeAndOpensPerApp() {
        let d = run([resume(at(9), "ig"), resume(at(9, 10), "yt"), resume(at(9, 30), "com.apple.loginwindow"),
                     resume(at(10), "ig"), UsageEvent(time: at(10, 5), type: .screenOff)])[day]!
        #expect(d.apps["ig"] == AppUsage(foregroundMs: 15 * min, opens: 2))
        #expect(d.apps["yt"] == AppUsage(foregroundMs: 20 * min, opens: 1))
        #expect(d.apps["com.apple.loginwindow"] == nil, "the login window is not use")
        #expect(d.totalMs == 35 * min)
        #expect(d.longestMs == 20 * min && d.longestApp == "yt")
    }

    @Test func sameAppAgainIsNotANewOpen() {
        let d = run([resume(at(8), "ig"), resume(at(8, 5), "ig"), UsageEvent(time: at(8, 20), type: .screenOff)])[day]!
        #expect(d.apps["ig"] == AppUsage(foregroundMs: 20 * min, opens: 1))
    }

    @Test func frontAppCountsUntilNow() {
        #expect(run([resume(at(14), "yt")], now: at(14, 25))[day]!.apps["yt"]!.foregroundMs == 25 * min)
    }

    @Test func hourlyBucketsAndLateNightSplitAcrossMidnight() {
        let yesterday = days.adding(-1, to: day)
        let out = run([resume(at(23, 40, yesterday), "ig"), UsageEvent(time: at(0, 20), type: .screenOff)], from: yesterday)
        #expect(out[yesterday]!.hourly[23] == 20 * min)
        #expect(out[day]!.hourly[0] == 20 * min)
        #expect(out[day]!.lateNightMs == 20 * min)
        #expect(out[yesterday]!.apps["ig"]!.opens == 1)
        #expect(out[day]!.apps["ig"]!.opens == 0)
    }

    @Test func appOpenedBeforeTheWindowIsClippedToIt() {
        let d = run([resume(at(23, 0, days.adding(-1, to: day)), "yt"), UsageEvent(time: at(0, 30), type: .screenOff)])[day]!
        #expect(d.apps["yt"] == AppUsage(foregroundMs: 30 * min, opens: 0))
    }

    @Test func pickupsUseUnlocksAndFirstPickupSkipsTheNight() {
        let d = run([UsageEvent(time: at(2), type: .unlock), UsageEvent(time: at(6, 45), type: .screenOn),
                     UsageEvent(time: at(6, 46), type: .unlock), UsageEvent(time: at(12), type: .unlock)])[day]!
        #expect(d.pickups == 3)
        #expect(d.firstPickupMinute == 6 * 60 + 46)
        let wakes = run([UsageEvent(time: at(7), type: .screenOn), UsageEvent(time: at(9), type: .screenOn)])[day]!
        #expect(wakes.pickups == 2 && wakes.firstPickupMinute == 7 * 60, "falls back to display wakes without unlocks")
    }

    @Test func focusOverlapIsCounted() {
        let d = run([resume(at(10), "ig"), UsageEvent(time: at(10, 30), type: .screenOff)], focus: [at(10, 20)...at(11)])[day]!
        #expect(d.focusMs == 10 * min)
    }

    @Test func daylightSavingHoursStayConsistent() {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        let ny = Days(calendar: c), dst = "2026-03-08"   // 02:00 → 03:00
        func t(_ h: Int, _ m: Int) -> Int64 { c.date(bySettingHour: h, minute: m, second: 0, of: ny.start(dst)!)!.epochMs }
        let d = UsageAggregator.aggregate([resume(t(1, 30), "ig"), UsageEvent(time: t(3, 30), type: .screenOff)],
                                          from: dst, until: dst, nowMs: t(23, 0), days: ny)[dst]!
        #expect(d.apps["ig"]!.foregroundMs == 60 * min, "only one real hour passed")
        #expect(d.hourly[1] == 30 * min && d.hourly[3] == 30 * min)
    }

    // MARK: Storage

    func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "usage-\(getpid())-\(Int.random(in: 0..<1_000_000))")
    }

    @Test func savesOwnerOnlyAndReloads() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let log = UsageLog(directory: dir, days: days)
        log.append(resume(at(9), "com.apple.Safari"), name: "Safari")
        log.append(UsageEvent(time: at(9, 30), type: .screenOff))
        log.save()
        #expect((try FileManager.default.attributesOfItem(atPath: dir.path)[.posixPermissions] as? Int) == 0o700)
        #expect((try FileManager.default.attributesOfItem(atPath: dir.appending(path: "events.json").path)[.posixPermissions] as? Int) == 0o600)
        let again = UsageLog(directory: dir, days: days)
        #expect(again.names["com.apple.Safari"] == "Safari")
        #expect(again.days(nowMs: at(12))[day]!.apps["com.apple.Safari"]!.foregroundMs == 30 * min)
    }

    @Test func aCrashDoesNotCountAsUse() {
        let log = UsageLog(directory: tempDir(), days: days)
        log.append(resume(at(9), "yt"))
        log.recover(lastAlive: at(9, 10))   // app died at ~9:10; relaunched at noon
        log.append(resume(at(12), "yt"))
        #expect(log.days(nowMs: at(12, 5))[day]!.apps["yt"] == AppUsage(foregroundMs: 15 * min, opens: 2))
    }

    @Test func oldDaysBecomeSummariesAndTheFrontAppCarriesOver() {
        let log = UsageLog(directory: tempDir(), days: days)
        let old = days.adding(-10, to: day)
        log.append(UsageEvent(time: at(8, 0, old), type: .unlock))
        log.append(resume(at(8, 0, old), "ig"), name: "Instagram")
        log.append(UsageEvent(time: at(9, 0, old), type: .screenOff))
        let cutoffDay = days.adding(-(UsageLog.rawDays - 1), to: day)
        log.append(resume(at(23, 0, days.adding(-1, to: cutoffDay)), "yt"))   // still in front across the cutoff
        let before = log.days(nowMs: at(1, 0, cutoffDay))
        log.compact(nowMs: at(12))
        #expect(log.summaries[old]?.apps["ig"]?.foregroundMs == 60 * min)
        #expect(log.summaries[old]?.pickups == 1)
        #expect(log.events.allSatisfy { $0.time >= days.start(cutoffDay)!.epochMs - 1 })
        let after = log.days(nowMs: at(1, 0, cutoffDay))
        #expect(after[cutoffDay]!.apps["yt"] == AppUsage(foregroundMs: 60 * min, opens: 0), "not a new open")
        #expect(before[old] == nil || before[old] == after[old])
        log.compact(nowMs: at(12, 0, days.adding(UsageLog.retentionDays, to: day)))
        #expect(log.summaries[old] == nil, "kept 90 days")
    }
}
