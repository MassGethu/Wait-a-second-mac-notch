import Foundation

/// One persisted deadline keeps sleep, restarts, and snoozes from creating a backlog.
public struct HydrationSchedule: Codable, Equatable {
    public static let defaultInterval = 20
    public static let snoozeMinutes = 5

    public private(set) var intervalMinutes = Self.defaultInterval
    public private(set) var nextReminder: Date?
    private var lastAcknowledgedAt: Date?
    private var acknowledgements = 0

    public init() {}

    public var isEnabled: Bool { nextReminder != nil }

    public mutating func setEnabled(_ enabled: Bool, at now: Date) {
        nextReminder = enabled ? deadline(after: intervalMinutes, at: now) : nil
    }

    public mutating func setInterval(_ minutes: Int, at now: Date) {
        intervalMinutes = min(max(minutes, 5), 120)
        reset(at: now)
    }

    public mutating func reset(at now: Date) {
        guard isEnabled else { return }
        nextReminder = deadline(after: intervalMinutes, at: now)
    }

    public mutating func snooze(at now: Date) {
        guard isEnabled else { return }
        nextReminder = deadline(after: Self.snoozeMinutes, at: now)
    }

    public mutating func deliverIfDue(at now: Date, canPresent: Bool) -> Bool {
        guard canPresent, let nextReminder, nextReminder <= now else { return false }
        reset(at: now)
        return true
    }

    public func acknowledgedCount(at now: Date, calendar: Calendar = .autoupdatingCurrent) -> Int {
        guard let lastAcknowledgedAt, calendar.isDate(lastAcknowledgedAt, inSameDayAs: now) else { return 0 }
        return acknowledgements
    }

    public mutating func acknowledge(at now: Date, calendar: Calendar = .autoupdatingCurrent) {
        guard isEnabled else { return }
        acknowledgements = acknowledgedCount(at: now, calendar: calendar) + 1
        lastAcknowledgedAt = now
    }

    private func deadline(after minutes: Int, at now: Date) -> Date {
        now.addingTimeInterval(Double(minutes) * 60)
    }
}
