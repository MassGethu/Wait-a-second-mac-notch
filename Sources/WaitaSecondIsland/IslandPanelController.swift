import AppKit
import IslandCore
import Observation
import SwiftUI

/// Hover is passive. An explicit open lets the nonactivating panel receive keyboard input.
final class IslandPanel: NSPanel {
    var keyboardEnabled = false
    override var canBecomeKey: Bool { keyboardEnabled }
    override var canBecomeMain: Bool { false }
}

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class IslandPanelController {
    static let panelSize = CGSize(width: 1110, height: 520)
    private static let hoverPreference = "island.opensOnHover"
    private static let displayPreference = "island.prefersNotchedDisplay"
    private static let motionPreference = "island.reducedMotion"
    private static let fullscreenPreference = "island.compactInFullscreen"

    private let model: IslandModel
    private let panel: IslandPanel
    private var geometry: NotchGeometry?
    private var screenFrame: CGRect = .zero
    private var observers: [NSObjectProtocol] = []
    private var spaceObserver: NSObjectProtocol?
    private var presentationObservation: NSKeyValueObservation?
    private var monitors: [Any] = []
    private var enterTask: Task<Void, Never>?
    private var leaveTask: Task<Void, Never>?
    private var heldOpen = false
    private var waitForExit = false
    private var observedPillRect: CGRect?
    private var previousPillRect: CGRect?
    private var resizedAt = Date.distantPast

    var opensOnHover: Bool {
        didSet {
            UserDefaults.standard.set(opensOnHover, forKey: Self.hoverPreference)
            cancelPending()
            if !opensOnHover && !heldOpen && !model.pinnedHover { model.hovered = false }
            trackPointer()
        }
    }

    var prefersNotchedDisplay: Bool {
        didSet {
            UserDefaults.standard.set(prefersNotchedDisplay, forKey: Self.displayPreference)
            dismiss()
            position()
        }
    }

    var reducedMotion: Bool {
        get { model.reducedMotion }
        set {
            model.reducedMotion = newValue
            UserDefaults.standard.set(newValue, forKey: Self.motionPreference)
        }
    }

    var compactInFullscreen: Bool {
        didSet {
            UserDefaults.standard.set(compactInFullscreen, forKey: Self.fullscreenPreference)
            applyCollectionBehavior()
            refreshPresentationPolicy()
        }
    }

    init(model: IslandModel) {
        self.model = model
        let defaults = UserDefaults.standard
        defaults.register(defaults: [Self.hoverPreference: true, Self.displayPreference: true])
        opensOnHover = defaults.bool(forKey: Self.hoverPreference)
        prefersNotchedDisplay = defaults.bool(forKey: Self.displayPreference)
        compactInFullscreen = defaults.bool(forKey: Self.fullscreenPreference)
        model.reducedMotion = defaults.bool(forKey: Self.motionPreference)
        panel = IslandPanel(contentRect: CGRect(origin: .zero, size: Self.panelSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        applyCollectionBehavior()
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true
        panel.isMovable = false
        let host = FirstMouseHostingView(rootView: IslandView(model: model))
        host.frame = CGRect(origin: .zero, size: Self.panelSize)
        panel.contentView = host

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.position() } })
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.refreshPresentationPolicy() } }
        presentationObservation = NSApp.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
            Task { @MainActor in self?.refreshPresentationPolicy() }
        }

        // Local events cover our windows. Global monitors cover other apps without consuming their clicks.
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp,
                                              .leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event, local: false) }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events.union([.mouseExited, .keyDown]), handler: { [weak self] event in
            let consumed = MainActor.assumeIsolated {
                guard let self else { return false }
                if event.type == .keyDown {
                    if self.panel.isKeyWindow && event.keyCode == 53 {
                        self.dismiss()
                        return true
                    }
                } else {
                    self.handle(event, local: true)
                }
                return false
            }
            return consumed ? nil : event
        }) { monitors.append(local) }
    }

    func show() {
        position()
        refreshPresentationPolicy()
        observeBounds()
    }

    func stop() {
        cancelPending()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        presentationObservation?.invalidate()
        presentationObservation = nil
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
    }

    var selectedScreen: NSScreen? {
        let screens = NSScreen.screens
        let notchedScreen = prefersNotchedDisplay ? screens.first(where: { $0.safeAreaInsets.top > 0 }) : nil
        return notchedScreen ?? screens.first
    }

    private func position() {
        guard let screen = selectedScreen else { return }
        let g = NotchGeometry(frame: screen.frame, safeAreaTop: screen.safeAreaInsets.top,
                              leftArea: screen.auxiliaryTopLeftArea, rightArea: screen.auxiliaryTopRightArea)
        geometry = g
        screenFrame = screen.frame
        model.notchWidth = g.notch.width
        model.pillHeight = g.pillHeight
        let size = g.fittingWindowSize(Self.panelSize, screenFrame: screen.frame)
        model.maximumPillWidth = max(0, size.width - 12)
        model.maximumPillHeight = size.height
        model.maximumRightOffset = min(78, max(0, (model.maximumPillWidth - g.notch.width) / 2))
        panel.setFrame(g.windowFrame(size: size, screenFrame: screen.frame), display: true)
        trackPointer()
    }

    private func applyCollectionBehavior() {
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle,
                                    compactInFullscreen ? .fullScreenAuxiliary : .fullScreenNone]
    }

    private func refreshPresentationPolicy() {
        let options = NSApp.currentSystemPresentationOptions
        let protectedPresentation = options.contains(.disableProcessSwitching)
        let fullscreen = options.contains(.fullScreen)
        model.presentationSuppressed = protectedPresentation || (fullscreen && !compactInFullscreen)
        model.compactOnly = fullscreen && compactInFullscreen && !protectedPresentation
        if !model.allowsInterruptions { dismiss() }
        if model.presentationSuppressed {
            panel.orderOut(nil)
        } else if !panel.isVisible {
            panel.orderFrontRegardless()
        }
        trackPointer()
    }

    /// A menu command explicitly opens the island and leaves the pointer free to travel to it.
    func openFromMenu() {
        refreshPresentationPolicy()
        guard model.allowsInterruptions else { return }
        cancelPending()
        waitForExit = false
        heldOpen = true
        if !model.hovered { model.beginHover() }
        panel.keyboardEnabled = true
        panel.makeKeyAndOrderFront(nil)
        model.keyboardOpen = true
        updateClickThrough()
    }

    /// Clicking a hover-open header holds it open. Clicking a held header dismisses it.
    func toggleFromHeader() {
        if heldOpen { dismiss() } else { openFromMenu() }
    }

    private var pillRect: CGRect {
        guard model.allowsInterruptions, let geometry else { return .zero }
        let now = Date()
        return geometry.islandFrame(width: model.pillWidth(at: now), height: model.surfaceHeight(at: now),
                                    screenFrame: screenFrame, offsetX: model.pillOffset(at: now))
    }

    var visibleIslandFrame: CGRect { pillRect }

    /// Read the same bounds used for drawing. A HUD may disappear while the pointer is stationary.
    private func observeBounds() {
        withObservationTracking {
            let rect = pillRect
            if rect != observedPillRect {
                previousPillRect = model.hovered ? observedPillRect : nil
                observedPillRect = rect
                resizedAt = .now
                leaveTask?.cancel()
                leaveTask = nil
                trackPointer(rect: rect)
            } else {
                updateClickThrough()
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeBounds() }
        }
    }

    private func updateClickThrough() {
        let point = NSEvent.mouseLocation
        let rect = pillRect
        setAcceptsClicks(!isOverCompactLyrics(point, pill: rect)
            && (model.fileShelf.isDragging || NotchGeometry.containsCursor(point, in: rect)))
    }

    private func isOverCompactLyrics(_ point: CGPoint, pill: CGRect) -> Bool {
        guard point.x >= pill.maxX, model.compactLyrics(at: .now) != nil else { return false }
        let width = CompactLyricsPreview.width(pillWidth: pill.width, maximumWidth: model.maximumPillWidth)
        guard width >= 100 else { return false }
        let frame = CGRect(x: pill.maxX + CompactLyricsPreview.gap,
                           y: pill.maxY - CompactLyricsPreview.topInset - CompactLyricsPreview.height,
                           width: width, height: CompactLyricsPreview.height)
        return NotchGeometry.containsCursor(point, in: frame)
    }

    private func setAcceptsClicks(_ accepts: Bool) {
        if panel.ignoresMouseEvents == accepts { panel.ignoresMouseEvents = !accepts }
    }

    private func handle(_ event: NSEvent, local: Bool) {
        guard model.allowsInterruptions else { return }
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            // App-owned popovers and companion panels may lie outside the notch's bounds.
            if local, let window = event.window, window !== panel { return }
            let point = local && event.window === panel
                ? panel.convertPoint(toScreen: event.locationInWindow) : NSEvent.mouseLocation
            let rect = pillRect
            if !NotchGeometry.containsCursor(point, in: rect) {
                // The panel can still be drawing the previous layout during a resize.
                if !local || event.window !== panel { dismiss() }
            } else if local, event.window === panel, model.hovered,
                      IslandPointerPolicy.isBodyClick(at: point, in: rect, headerHeight: model.pillHeight) {
                // A control can shrink or move the panel on mouse-up. Keep the session held before it acts.
                cancelPending()
                heldOpen = true
                panel.keyboardEnabled = true
                if !panel.isKeyWindow { panel.makeKey() }
                model.keyboardOpen = true
            }
        default:
            // AppKit/SwiftUI validate actual drops in the Shelf. Pointer drags only update hit testing.
            trackPointer()
        }
    }

    private func trackPointer(rect observedRect: CGRect? = nil) {
        guard model.allowsInterruptions else {
            if model.compactLyricsHovered { model.compactLyricsHovered = false }
            setAcceptsClicks(false)
            return
        }
        if model.fileShelf.isDragging {
            cancelPending()
            updateClickThrough()
            return
        }
        let point = NSEvent.mouseLocation
        let lyricsHovered = isOverCompactLyrics(point, pill: observedRect ?? pillRect)
        if model.compactLyricsHovered != lyricsHovered { model.compactLyricsHovered = lyricsHovered }
        // Most pointer events arrive far from the island. Skip widget layout and AppKit updates there.
        if !model.hovered && enterTask == nil && !NotchGeometry.containsCursor(point, in: panel.frame) {
            waitForExit = false
            setAcceptsClicks(false)
            return
        }
        let rect = observedRect ?? pillRect
        let inside = NotchGeometry.containsCursor(point, in: rect)
        setAcceptsClicks(inside && !lyricsHovered)
        guard !model.pinnedHover else { return }
        // Hysteresis belongs to hover alone; the transparent margin always passes clicks through.
        let near = IslandPointerPolicy.isNear(point, rect: rect, screen: screenFrame)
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
                let delay = IslandPointerPolicy.exitDelay(at: point, previousRect: previousPillRect,
                                                          screen: screenFrame, resizedAt: resizedAt, now: .now)
                leaveTask = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(delay))
                    guard let self, !Task.isCancelled else { return }
                    self.leaveTask = nil
                    guard !self.heldOpen,
                          !IslandPointerPolicy.isNear(NSEvent.mouseLocation, rect: self.pillRect,
                                                      screen: self.screenFrame) else { return }
                    self.model.hovered = false
                }
            }
        }
    }

    func dismiss() {
        guard !model.pinnedHover else { return }
        cancelPending()
        heldOpen = false
        model.keyboardOpen = false
        if panel.isKeyWindow { panel.resignKey() }
        panel.keyboardEnabled = false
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
