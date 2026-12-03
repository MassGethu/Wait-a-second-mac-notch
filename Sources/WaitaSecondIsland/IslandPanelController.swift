import AppKit
import IslandCore
import Observation
import SwiftUI

/// Receives clicks without taking keyboard focus away from the active app.
final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class IslandPanelController {
    static let panelSize = CGSize(width: 640, height: 360)
    private static let hoverPreference = "island.opensOnHover"
    private static let hoverSlop: CGFloat = 6

    private let model: IslandModel
    private let panel: IslandPanel
    private var geometry: NotchGeometry?
    private var screenFrame: CGRect = .zero
    private var observers: [NSObjectProtocol] = []
    private var monitors: [Any] = []
    private var enterTask: Task<Void, Never>?
    private var leaveTask: Task<Void, Never>?
    private var heldOpen = false
    private var waitForExit = false
    private var isDraggingFile = false
    var onFileDragEntered: () -> Void = {}

    var opensOnHover: Bool {
        didSet {
            UserDefaults.standard.set(opensOnHover, forKey: Self.hoverPreference)
            cancelPending()
            if !opensOnHover && !heldOpen && !model.pinnedHover { model.hovered = false }
            trackPointer()
        }
    }

    init(model: IslandModel) {
        self.model = model
        UserDefaults.standard.register(defaults: [Self.hoverPreference: true])
        opensOnHover = UserDefaults.standard.bool(forKey: Self.hoverPreference)
        panel = IslandPanel(contentRect: CGRect(origin: .zero, size: Self.panelSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true
        panel.isMovable = false
        let host = FirstMouseHostingView(rootView: IslandView(model: model))
        host.frame = CGRect(origin: .zero, size: Self.panelSize)
        panel.contentView = host

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.position() } })

        // Local events cover our windows. Global monitors cover other apps without consuming their clicks.
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp,
                                              .leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events.union(.mouseExited), handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }) { monitors.append(local) }
    }

    func show() {
        position()
        panel.orderFrontRegardless()
        observeBounds()
    }

    private func position() {
        let screens = NSScreen.screens
        guard let screen = screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? screens.first else { return }
        let g = NotchGeometry(frame: screen.frame, safeAreaTop: screen.safeAreaInsets.top,
                              leftArea: screen.auxiliaryTopLeftArea, rightArea: screen.auxiliaryTopRightArea)
        geometry = g
        screenFrame = screen.frame
        model.notchWidth = g.notch.width
        model.pillHeight = g.pillHeight
        panel.setFrame(g.windowFrame(size: Self.panelSize, screenFrame: screen.frame), display: true)
        trackPointer()
    }

    /// A menu command explicitly opens the island and leaves the pointer free to travel to it.
    func openFromMenu() {
        cancelPending()
        waitForExit = false
        heldOpen = true
        if !model.hovered { model.beginHover() }
        panel.orderFrontRegardless()
        updateClickThrough()
    }

    /// Clicking a hover-open header holds it open. Clicking a held header dismisses it.
    func toggleFromHeader() {
        if heldOpen { dismiss() } else { openFromMenu() }
    }

    private var pillRect: CGRect {
        guard let geometry else { return .zero }
        let now = Date()
        let rows = model.rowsHeight(at: now)
        let celebration: CGFloat = model.expanded && model.scrolling(at: now) != nil ? 26 : 0
        let height = model.pillHeight + rows + (rows > 0 ? 4 : 0) + celebration
        return geometry.islandFrame(width: model.pillWidth, height: height, screenFrame: screenFrame)
    }

    /// Read the same bounds used for drawing. A HUD may disappear while the pointer is stationary.
    private func observeBounds() {
        withObservationTracking {
            updateClickThrough()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeBounds() }
        }
    }

    private func updateClickThrough() {
        setAcceptsClicks(model.fileShelf.isDragging || NotchGeometry.containsCursor(NSEvent.mouseLocation, in: pillRect))
    }

    private func setAcceptsClicks(_ accepts: Bool) {
        if panel.ignoresMouseEvents == accepts { panel.ignoresMouseEvents = !accepts }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            if !NotchGeometry.containsCursor(NSEvent.mouseLocation, in: pillRect) { dismiss() }
        case .leftMouseDragged:
            let inside = NotchGeometry.containsCursor(NSEvent.mouseLocation, in: pillRect)
            if inside && !isDraggingFile && !model.pinnedHover && model.dmCheckin == nil,
               NSPasteboard(name: .drag).types?.contains(.fileURL) == true {
                cancelPending()
                isDraggingFile = true
                if !model.hovered { model.beginHover() }
                onFileDragEntered()
            }
            trackPointer()
        case .leftMouseUp:
            isDraggingFile = false
            trackPointer()
        default:
            // External drags may finish in a destination that consumes the mouse-up.
            if NSEvent.pressedMouseButtons & 1 == 0 { isDraggingFile = false }
            trackPointer()
        }
    }

    private func trackPointer() {
        if model.fileShelf.isDragging {
            cancelPending()
            updateClickThrough()
            return
        }
        let point = NSEvent.mouseLocation
        // Most pointer events arrive far from the island. Skip widget layout and AppKit updates there.
        if !model.hovered && enterTask == nil && !NotchGeometry.containsCursor(point, in: panel.frame) {
            waitForExit = false
            setAcceptsClicks(false)
            return
        }
        let rect = pillRect
        let inside = NotchGeometry.containsCursor(point, in: rect)
        setAcceptsClicks(inside)
        guard !model.pinnedHover else { return }
        // Hysteresis belongs to hover alone; the transparent margin always passes clicks through.
        let hoverBounds = rect.insetBy(dx: -Self.hoverSlop, dy: -Self.hoverSlop).intersection(screenFrame)
        let near = NotchGeometry.containsCursor(point, in: hoverBounds)
        if !near { waitForExit = false }
        if inside || (model.hovered && near) {
            leaveTask?.cancel()
            leaveTask = nil
            if !model.hovered && !waitForExit && opensOnHover && enterTask == nil {
                enterTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(130))
                    guard let self, !Task.isCancelled else { return }
                    self.enterTask = nil
                    if NotchGeometry.containsCursor(NSEvent.mouseLocation, in: self.pillRect) { self.model.beginHover() }
                }
            }
        } else {
            enterTask?.cancel()
            enterTask = nil
            if model.hovered && !heldOpen && leaveTask == nil {
                leaveTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(250))
                    guard let self, !Task.isCancelled else { return }
                    self.leaveTask = nil
                    self.model.hovered = false
                    self.isDraggingFile = false
                }
            }
        }
    }

    private func dismiss() {
        guard !model.pinnedHover else { return }
        cancelPending()
        heldOpen = false
        model.hovered = false
        waitForExit = NotchGeometry.containsCursor(NSEvent.mouseLocation, in: pillRect)
        updateClickThrough()
    }

    private func cancelPending() {
        enterTask?.cancel()
        enterTask = nil
        leaveTask?.cancel()
        leaveTask = nil
    }
}

enum IslandPointerPolicy {
    static func isBodyClick(at point: CGPoint, in rect: CGRect, headerHeight: CGFloat) -> Bool {
        NotchGeometry.containsCursor(point, in: rect) && point.y < rect.maxY - headerHeight
    }

    static func isNear(_ point: CGPoint, rect: CGRect, screen: CGRect) -> Bool {
        !rect.isEmpty && NotchGeometry.containsCursor(point, in: rect.insetBy(dx: -6, dy: -6).intersection(screen))
    }

    static func exitDelay(at point: CGPoint, previousRect: CGRect?, screen: CGRect,
                          resizedAt: Date, now: Date) -> TimeInterval {
        guard let previousRect, isNear(point, rect: previousRect, screen: screen) else { return 0.25 }
        return max(0.25, 0.42 - now.timeIntervalSince(resizedAt))
    }
}
