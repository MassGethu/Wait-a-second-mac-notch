import AppKit
import IslandCore
import SwiftUI

/// A borderless panel that never takes focus.
final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Lets the first click on a button work even though our app is never active.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Owns the panel, keeps it on the notch screen, repositions it when displays change, and makes
/// only the pill clickable: everywhere else, clicks fall through to the apps below.
@MainActor
final class IslandPanelController {
    /// Room for the expanded island, the controls row and the "+1" falling below. Transparent outside the pill.
    static let panelSize = CGSize(width: 640, height: 240)
    /// Extra margin around the pill before hover starts/ends, so the edge doesn't flicker.
    static let hoverSlop: CGFloat = 6

    private let model: IslandModel
    private let panel: IslandPanel
    private var geometry: NotchGeometry?
    private var screenFrame: CGRect = .zero
    private var observers: [NSObjectProtocol] = []
    private var monitors: [Any] = []
    private var leaveTask: Task<Void, Never>?

    init(model: IslandModel) {
        self.model = model
        panel = IslandPanel(contentRect: CGRect(origin: .zero, size: Self.panelSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // Above the menu bar so the pill can cover the notch strip.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.isMovable = false
        let host = FirstMouseHostingView(rootView: IslandView(model: model))
        host.frame = CGRect(origin: .zero, size: Self.panelSize)
        panel.contentView = host

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.position() } })

        // Mouse-moved monitors need no Accessibility permission (only key monitors do).
        // Global: pointer over other apps. Local: pointer over our own panel once it takes clicks.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.trackPointer() }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .mouseExited], handler: { [weak self] event in
            MainActor.assumeIsolated { self?.trackPointer() }
            return event
        }) { monitors.append(local) }
    }

    func show() {
        position()
        panel.orderFrontRegardless()
    }

    /// The built-in display (the one with a notch) if there is one, else the main screen.
    private var targetScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func position() {
        guard let screen = targetScreen else { return }
        let g = NotchGeometry(frame: screen.frame, safeAreaTop: screen.safeAreaInsets.top,
                              leftArea: screen.auxiliaryTopLeftArea, rightArea: screen.auxiliaryTopRightArea)
        geometry = g
        screenFrame = screen.frame
        model.notchWidth = g.hasNotch ? g.notch.width : 0
        model.pillHeight = g.pillHeight
        panel.setFrame(g.windowFrame(size: Self.panelSize, screenFrame: screen.frame), display: true)
    }

    /// The pill's area in screen coordinates (AppKit: origin bottom-left).
    private var pillRect: CGRect {
        guard let g = geometry else { return .zero }
        let width = max(model.pillWidth, 200)   // an idle pill is just the notch: keep a usable target
        var height = model.pillHeight
        height += model.rowsHeight(at: Date())
        return CGRect(x: g.notch.midX - width / 2, y: screenFrame.maxY - height, width: width, height: height)
            .insetBy(dx: -Self.hoverSlop, dy: -Self.hoverSlop)
    }

    private func trackPointer() {
        if model.pinnedHover { panel.ignoresMouseEvents = false; return }
        let inside = pillRect.contains(NSEvent.mouseLocation)
        panel.ignoresMouseEvents = !inside
        if inside {
            leaveTask?.cancel()
            leaveTask = nil
            if !model.hovered { model.beginHover() }
        } else if model.hovered, leaveTask == nil {
            // A short delay so moving between buttons, or brushing the edge, doesn't collapse it.
            leaveTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, !Task.isCancelled else { return }
                self.leaveTask = nil
                if !self.pillRect.contains(NSEvent.mouseLocation) { self.model.hovered = false }
            }
        }
    }
}
