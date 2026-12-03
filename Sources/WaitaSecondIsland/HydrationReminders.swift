import AppKit
import IslandCore
import Observation

@MainActor @Observable
final class HydrationReminders: NSObject, NSMenuDelegate {
    private static let settingsKey = "island.waterReminders"
    private static let policyKey = "island.waterReminders.twentyMinutePolicy"
    private static let retryInterval: TimeInterval = 30
    private static let promptDuration: TimeInterval = 7
    private let defaults: UserDefaults
    private(set) var schedule: HydrationSchedule
    private(set) var promptExpiry: Date?
    var isShowing: Bool { promptExpiry != nil }

    private enum Suspension: Hashable { case sleep, screen, session }
    @ObservationIgnored private var suspensions = Set<Suspension>()
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var hideTimer: Timer?
    @ObservationIgnored private var canPresent: ((Date) -> Bool)?
    @ObservationIgnored private var pendingPolicyWrite: Bool

    init(defaults: UserDefaults = .standard, at now: Date = .now) {
        self.defaults = defaults
        let saved = defaults.data(forKey: Self.settingsKey)
            .flatMap { try? JSONDecoder().decode(HydrationSchedule.self, from: $0) }
        var current = saved ?? HydrationSchedule()
        let needsUpgrade = !defaults.bool(forKey: Self.policyKey)
        if needsUpgrade || saved == nil {
            // The old policy shipped off by default. Start the requested cadence once, then preserve user choices.
            current.setInterval(HydrationSchedule.defaultInterval, at: now)
            current.setEnabled(true, at: now)
        }
        schedule = current
        pendingPolicyWrite = needsUpgrade || saved == nil
    }

    func start(canPresent: @escaping (Date) -> Bool) {
        guard self.canPresent == nil else { return }
        self.canPresent = canPresent
        if pendingPolicyWrite {
            save()
            defaults.set(true, forKey: Self.policyKey)
            pendingPolicyWrite = false
        }
        observe(NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, reason: .sleep)
        observe(NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, reason: .screen)
        observe(NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, reason: .session)
        refresh()
    }

    func stop() {
        canPresent = nil
        timer?.invalidate()
        timer = nil
        dismissPrompt()
        let center = NSWorkspace.shared.notificationCenter
        observers.forEach { center.removeObserver($0) }
        observers.removeAll()
        suspensions.removeAll()
    }

    @objc func acknowledge() {
        guard isShowing else { return }
        schedule.acknowledge(at: .now)
        dismissPrompt()
        save()
    }

    @objc func snooze() {
        guard isShowing else { return }
        schedule.snooze(at: .now)
        dismissPrompt()
        save()
        refresh()
    }

    @objc func dismissPrompt() {
        hideTimer?.invalidate()
        hideTimer = nil
        promptExpiry = nil
    }

    func menuItem() -> NSMenuItem {
        let item = NSMenuItem(title: "Water Reminders", action: nil, keyEquivalent: "")
        let menu = NSMenu(title: item.title)
        menu.delegate = self
        item.submenu = menu
        menuNeedsUpdate(menu)
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let toggle = menu.addItem(withTitle: "Enable Water Reminders", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.target = self
        toggle.state = schedule.isEnabled ? .on : .off

        let options = NSMenu(title: "Interval")
        let selected = schedule.intervalMinutes
        let intervals = Set([5, 10, 15, 20, 25, 30, 45, 60, 90, 120, selected]).sorted()
        for minutes in intervals {
            let item = options.addItem(withTitle: "\(minutes) min", action: #selector(changeInterval(_:)), keyEquivalent: "")
            item.target = self
            item.tag = minutes
            item.state = minutes == selected ? .on : .off
        }
        menu.addItem(withTitle: "Interval", action: nil, keyEquivalent: "").submenu = options

        if let next = schedule.nextReminder {
            menu.addItem(withTitle: "Restart Timer", action: #selector(restartTimer), keyEquivalent: "").target = self
            if isShowing {
                menu.addItem(withTitle: "Mark Water Reminder Done", action: #selector(acknowledge), keyEquivalent: "").target = self
                menu.addItem(withTitle: "Snooze 5 min", action: #selector(snooze), keyEquivalent: "").target = self
                menu.addItem(withTitle: "Dismiss Water Reminder", action: #selector(dismissPrompt), keyEquivalent: "").target = self
            }
            menu.addItem(.separator())
            let status = next <= .now ? "Reminder pending" : "Next at \(next.formatted(date: .omitted, time: .shortened))"
            menu.addItem(withTitle: status, action: nil, keyEquivalent: "")
            let count = schedule.acknowledgedCount(at: .now)
            menu.addItem(withTitle: "Acknowledged today: \(count)", action: nil, keyEquivalent: "")
        }
    }

    @objc private func toggleEnabled() {
        schedule.setEnabled(!schedule.isEnabled, at: .now)
        reschedule()
    }

    @objc private func changeInterval(_ sender: NSMenuItem) {
        guard sender.tag != schedule.intervalMinutes else { return }
        schedule.setInterval(sender.tag, at: .now)
        reschedule()
    }

    @objc private func restartTimer() {
        schedule.reset(at: .now)
        reschedule()
    }

    private func reschedule() {
        dismissPrompt()
        save()
        refresh()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(schedule) {
            defaults.set(data, forKey: Self.settingsKey)
        }
    }

    private func refresh() {
        timer?.invalidate()
        timer = nil
        guard let canPresent, let next = schedule.nextReminder, suspensions.isEmpty else { return }
        let now = Date()
        if next <= now {
            guard schedule.deliverIfDue(at: now, canPresent: canPresent(now)) else {
                arm(after: Self.retryInterval)
                return
            }
            save()
            showPrompt(at: now)
        }
        if let next = schedule.nextReminder { arm(after: next.timeIntervalSince(now)) }
    }

    private func arm(after delay: TimeInterval) {
        let timer = Timer(timeInterval: max(0.1, delay), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 2
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func showPrompt(at now: Date) {
        let expiry = now.addingTimeInterval(Self.promptDuration)
        promptExpiry = expiry
        let timer = Timer(fire: expiry, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismissPrompt() }
        }
        hideTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func observe(_ unavailable: Notification.Name, _ available: Notification.Name, reason: Suspension) {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: unavailable, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.suspend(reason) }
        })
        observers.append(center.addObserver(forName: available, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.suspensions.remove(reason)
                self?.refresh()
            }
        })
    }

    private func suspend(_ reason: Suspension) {
        suspensions.insert(reason)
        dismissPrompt()
        refresh()
    }
}
