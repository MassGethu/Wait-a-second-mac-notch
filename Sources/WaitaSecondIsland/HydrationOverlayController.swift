import AppKit
import IslandCore
import Observation
import SwiftUI

/// The notification is click-through and lives independently of the selected island page.
@MainActor
final class HydrationOverlayController {
    private let reminders: HydrationReminders
    private let screen: () -> NSScreen?
    private let canShow: () -> Bool
    private let panel: NSPanel
    private var isActive = false
    private var screenObserver: NSObjectProtocol?

    init(reminders: HydrationReminders, screen: @escaping () -> NSScreen?, canShow: @escaping () -> Bool) {
        self.reminders = reminders
        self.screen = screen
        self.canShow = canShow
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 5)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.contentView = NSHostingView(rootView: HydrationReminderView())
    }

    func start() {
        guard !isActive else { return }
        isActive = true
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                                 object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshVisibility() }
        }
        observeVisibility()
    }

    func stop() {
        isActive = false
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        panel.orderOut(nil)
    }

    private func observeVisibility() {
        guard isActive else { return }
        withObservationTracking {
            refreshVisibility()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeVisibility() }
        }
    }

    private func refreshVisibility() {
        guard reminders.isShowing, canShow(), let screen = screen() else {
            panel.orderOut(nil)
            return
        }
        let geometry = NotchGeometry(frame: screen.frame, safeAreaTop: screen.safeAreaInsets.top,
                                     leftArea: screen.auxiliaryTopLeftArea, rightArea: screen.auxiliaryTopRightArea)
        let frame = Self.noticeFrame(geometry: geometry, screenFrame: screen.frame)
        guard !frame.isEmpty else { panel.orderOut(nil); return }
        panel.setFrame(frame, display: true)
        if !panel.isVisible {
            panel.orderFrontRegardless()
            NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
                .announcement: "Time to drink some water",
                .priority: NSAccessibilityPriorityLevel.medium.rawValue,
            ])
        }
    }

    static func noticeFrame(geometry: NotchGeometry, screenFrame: CGRect) -> CGRect {
        let size = geometry.fittingWindowSize(CGSize(width: 254, height: 42), screenFrame: screenFrame)
        return geometry.windowFrame(size: size, screenFrame: screenFrame)
            .offsetBy(dx: 0, dy: -(geometry.pillHeight + 3))
            .intersection(screenFrame)
    }
}
