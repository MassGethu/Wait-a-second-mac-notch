import Foundation

/// Durable, non-personal recovery journal. A new boot always ends a session.
public struct SleepOverrideRecord: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable { case preparing, active, restoring }
    public var original: Bool
    public var deadline: Date?
    public var bootTime: Int64
    public var phase: Phase

    public init(original: Bool, deadline: Date?, bootTime: Int64, phase: Phase) {
        self.original = original
        self.deadline = deadline
        self.bootTime = bootTime
        self.phase = phase
    }

    public func needsRecovery(now: Date, bootTime: Int64) -> Bool {
        phase != .active || self.bootTime != bootTime || deadline.map { $0 <= now } == true
    }
}

/// Callers serialize these transactions across processes. Persist before changing power settings;
/// retain the journal until restoration has succeeded and been verified.
public struct SleepOverrideEngine {
    public var load: () throws -> SleepOverrideRecord?
    public var save: (SleepOverrideRecord) throws -> Void
    public var remove: () throws -> Void
    public var readDisabled: () throws -> Bool
    public var setDisabled: (Bool) throws -> Void
    public var now: () -> Date
    public var bootTime: () throws -> Int64

    public init(load: @escaping () throws -> SleepOverrideRecord?,
                save: @escaping (SleepOverrideRecord) throws -> Void,
                remove: @escaping () throws -> Void,
                readDisabled: @escaping () throws -> Bool,
                setDisabled: @escaping (Bool) throws -> Void,
                now: @escaping () -> Date = Date.init,
                bootTime: @escaping () throws -> Int64) {
        self.load = load; self.save = save; self.remove = remove
        self.readDisabled = readDisabled; self.setDisabled = setDisabled
        self.now = now; self.bootTime = bootTime
    }

    public enum Failure: Error { case verification, invalidDuration }

    public func start(seconds: Int?) throws {
        if let seconds, !(1...7_200).contains(seconds) { throw Failure.invalidDuration }
        try recover()
        let previous = try load()
        var record = try SleepOverrideRecord(original: previous?.original ?? readDisabled(),
            deadline: seconds.map { now().addingTimeInterval(Double($0)) },
            bootTime: bootTime(), phase: .preparing)
        // An existing session already owns the override; only replace its deadline.
        if previous != nil, try readDisabled() {
            record.phase = .active
            try save(record)
            return
        }
        try save(record)
        do {
            try setDisabled(true)
            guard try readDisabled() else { throw Failure.verification }
            record.phase = .active
            try save(record)
        } catch {
            // If rollback fails, the preparing journal remains for launchd to retry.
            try? stop()
            throw error
        }
    }

    public func stop() throws {
        guard var record = try load() else { return }
        record.phase = .restoring
        try save(record)
        try setDisabled(record.original)
        guard try readDisabled() == record.original else { throw Failure.verification }
        try remove()
    }

    public func recover() throws {
        if let record = try load(), try record.needsRecovery(now: now(), bootTime: bootTime()) {
            try stop()
        }
    }

    /// pmset omits an unset SleepDisabled key, whose effective value is false.
    /// Reject missing headers, unexpected values, and duplicate keys rather than guessing.
    public static func parseDisabled(_ output: String) throws -> Bool {
        guard output.hasPrefix("System-wide power settings:") else { throw Failure.verification }
        let global = output.components(separatedBy: "Currently in use:")[0]
        let values = global.split(separator: "\n").compactMap { line -> String? in
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.first == "SleepDisabled" else { return nil }
            return fields.count == 2 ? String(fields[1]) : "invalid"
        }
        guard values.count <= 1 else { throw Failure.verification }
        switch values.first {
        case nil, "0": return false
        case "1": return true
        default: throw Failure.verification
        }
    }
}
