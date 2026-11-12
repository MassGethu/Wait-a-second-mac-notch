import Foundation

public enum FocusMode: String, Sendable, Codable {
    case light = "LIGHT"
    case strict = "STRICT"
}

/// The island's copy of the extension's active `FocusSession`.
/// Times are epoch milliseconds, exactly as the extension stores them, so the countdown is
/// computed from timestamps (it stays right through sleep/wake) instead of being ticked down.
/// Sessions can't be paused; `accumulatedPausedTime` is non-zero only for a session an older
/// extension version had paused before it was resumed on update.
public struct FocusSnapshot: Equatable, Sendable, Codable {
    public var id: String?
    public var topic: String
    public var mode: FocusMode
    public var plannedDurationMinutes: Double
    public var startTimestamp: Int64
    public var accumulatedPausedTime: Int64

    public init(topic: String, mode: FocusMode, plannedDurationMinutes: Double,
                startTimestamp: Int64, accumulatedPausedTime: Int64 = 0, id: String? = nil) {
        self.id = id
        self.topic = topic
        self.mode = mode
        self.plannedDurationMinutes = plannedDurationMinutes
        self.startTimestamp = startTimestamp
        self.accumulatedPausedTime = accumulatedPausedTime
    }

    public var plannedMs: Int64 { Int64(plannedDurationMinutes * 60_000) }

    /// Mirrors `elapsed()` in the extension's `src/shared/timer.ts`.
    public func elapsedMs(at nowMs: Int64) -> Int64 {
        min(plannedMs, max(0, nowMs - startTimestamp - accumulatedPausedTime))
    }

    /// Mirrors `remaining()` in `timer.ts`.
    public func remainingMs(at nowMs: Int64) -> Int64 {
        max(0, plannedMs - elapsedMs(at: nowMs))
    }

    public func remainingMs(at date: Date) -> Int64 { remainingMs(at: date.epochMs) }
}

public extension Date {
    var epochMs: Int64 { Int64((timeIntervalSince1970 * 1000).rounded()) }
}
