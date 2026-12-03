import Foundation
import IslandCore
import IOKit.pwr_mgt

enum KeepAwakeDuration: Int, CaseIterable, Identifiable {
    case fifteenMinutes = 15, thirtyMinutes = 30, oneHour = 60, twoHours = 120, untilTurnedOff = 0

    var id: Int { rawValue }
    var seconds: Double? { rawValue == 0 ? nil : Double(rawValue * 60) }
    var title: String {
        switch self {
        case .fifteenMinutes, .thirtyMinutes: "\(rawValue) minutes"
        case .oneHour: "1 hour"
        case .twoHours: "2 hours"
        case .untilTurnedOff: "Until off or restart"
        }
    }
}

@MainActor
final class KeepAwakeController {
    enum State: Equatable {
        case off, on(until: Date?), unavailable

        var isOn: Bool {
            if case .on = self { return true }
            return false
        }
    }

    private(set) var state: State = .off
    private(set) var busy = false
    private(set) var errorMessage: String?
    var onChange: (State) -> Void = { _ in }
    private let change: (Int?, Bool) async throws -> Void
    private let status: () async throws -> SleepOverrideRecord?
    private var polling: Task<Void, Never>?
    private var displayAssertion: IOPMAssertionID?
    private let managesDisplay: Bool

    init(managesDisplay: Bool = true, change: @escaping (Int?, Bool) async throws -> Void = { seconds, stop in
        try await SleepOverrideService().change(seconds: seconds, stop: stop)
    }, status: @escaping () async throws -> SleepOverrideRecord? = {
        try await SleepOverrideService().status()
    }) {
        self.managesDisplay = managesDisplay
        self.change = change
        self.status = status
    }

    func monitor() {
        guard polling == nil else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if !self.busy { await self.refresh() }
                do { try await Task.sleep(for: .seconds(2)) }
                catch { return }
            }
        }
    }

    func start(seconds: Double?) {
        if let seconds, !seconds.isFinite || seconds < 1 || seconds > 7_200 { return }
        perform(seconds: seconds.map { Int($0.rounded(.up)) }, stop: false)
    }

    func stop() { perform(seconds: nil, stop: true) }

    /// The system recovery job owns restoration. Quitting must not cancel its timer or prompt at exit.
    func shutdown() {
        polling?.cancel()
        polling = nil
        releaseDisplayAssertion()
    }

    private func perform(seconds: Int?, stop: Bool) {
        guard !busy else { return }
        busy = true
        errorMessage = nil
        onChange(state)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.change(seconds, stop)
                await self.refresh()
            } catch {
                // Cancellation/denial and command failure never imply that sleep was restored.
                await self.refresh()
                self.errorMessage = stop
                    ? "Couldn’t restore sleep. Recovery will retry; try Turn off again."
                    : "Keep Awake wasn’t confirmed. Administrator approval is required."
                if !self.state.isOn { self.state = .unavailable }
            }
            self.busy = false
            self.onChange(self.state)
        }
    }

    private func refresh() async {
        do {
            if let record = try await status() {
                state = .on(until: record.deadline)
                if record.phase != .active || record.deadline.map({ $0 <= .now }) == true {
                    errorMessage = "Restoring original sleep setting…"
                }
            } else {
                state = .off
                errorMessage = nil
            }
        } catch {
            errorMessage = "Couldn’t verify the sleep setting."
            if !state.isOn { state = .unavailable }
        }
        if managesDisplay {
            if state.isOn, displayAssertion == nil {
                var assertion: IOPMAssertionID = 0
                if IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                    IOPMAssertionLevel(kIOPMAssertionLevelOn), "Wait a Second: Keep awake" as CFString,
                    &assertion) == kIOReturnSuccess {
                    displayAssertion = assertion
                }
            } else if !state.isOn {
                releaseDisplayAssertion()
            }
        }
        onChange(state)
    }

    private func releaseDisplayAssertion() {
        if let displayAssertion { _ = IOPMAssertionRelease(displayAssertion) }
        displayAssertion = nil
    }
}
