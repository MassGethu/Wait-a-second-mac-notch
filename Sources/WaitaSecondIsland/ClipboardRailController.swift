import AppKit
import IslandCore
import Observation
import SwiftUI

/// A separate row of drag sources hung alongside the notch on the selected display.
@MainActor
final class ClipboardRailController {
    private let history: IslandClipboard
    private let anchor: () -> (NSScreen, CGRect)?
    private let canShow: () -> Bool
    private let panel = IslandPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered, defer: false)
    private let host: FirstMouseHostingView<ClipboardRail>
    private var layout: ClipboardRailLayout?
    private var pointerPoll: Timer?
    private var screenObserver: NSObjectProtocol?
    private var sessionObservers: [NSObjectProtocol] = []
    private var hideTask: Task<Void, Never>?
    private var observationID: UUID?
    private var requested = false
    private var running = false

    init(history: IslandClipboard, anchor: @escaping () -> (NSScreen, CGRect)?, canShow: @escaping () -> Bool) {
        self.history = history
        self.anchor = anchor
        self.canShow = canShow
        host = FirstMouseHostingView(rootView: ClipboardRail(history: history, layout: nil, touched: {}, dismiss: {}, paste: { _ in }))
        panel.contentView = host
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.title = "Recent Clipboard"
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
    }

    func start() {
        guard !running else { return }
        running = true
        history.onRecentPasteboardBurst = { [weak self] in self?.reveal() }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            sessionObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in MainActor.assumeIsolated { self?.dismiss() } })
        }
    }

    func stop() {
        running = false
        history.onRecentPasteboardBurst = {}
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        sessionObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        sessionObservers.removeAll()
        dismiss()
    }

    func reveal() {
        guard running, canShow(), history.monitoring, !history.recentPasteboardEntries.isEmpty else { return }
        if requested {
            refresh()
        } else {
            requested = true
            let id = UUID()
            observationID = id
            observe(id: id)
        }
        armHide()
    }

    func dismiss() {
        requested = false
        observationID = nil
        hideTask?.cancel()
        hideTask = nil
        orderOut()
    }

    func refresh() {
        guard requested else { return }
        guard canShow(), history.monitoring, !history.recentPasteboardEntries.isEmpty else {
            dismiss()
            return
        }
        if !history.autoCollapse {
            hideTask?.cancel()
            hideTask = nil
        }
        guard let (screen, island) = anchor(),
              let nextLayout = ClipboardRailLayout(
                screen: screen.frame, visible: screen.visibleFrame, notchHeight: screen.safeAreaInsets.top,
                island: island, itemCount: min(history.visibleCount, history.recentPasteboardEntries.count)
              ) else {
            orderOut()
            return
        }
        if layout != nextLayout {
            layout = nextLayout
            host.rootView = ClipboardRail(
                history: history, layout: nextLayout,
                touched: { [weak self] in self?.armHide() },
                dismiss: { [weak self] in self?.dismiss() },
                paste: { [weak self] in self?.paste($0) }
            )
            panel.setFrame(nextLayout.frame, display: true)
        }
        if !panel.isVisible {
            panel.orderFrontRegardless()
            startPointerPolling()
        }
        if hideTask == nil { armHide() }
        updateClickThrough()
    }

    private func paste(_ entry: IslandClipboard.Entry) {
        let target = NSWorkspace.shared.frontmostApplication
        guard history.copy(entry) else { return }
        armHide()
        guard let target, target.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        guard CGPreflightPostEventAccess() else {
            _ = CGRequestPostEventAccess()
            return
        }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier,
              let down = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: false) else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(target.processIdentifier)
        up.postToPid(target.processIdentifier)
    }

    private func observe(id: UUID) {
        guard running, requested, observationID == id else { return }
        withObservationTracking {
            refresh()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe(id: id) }
        }
    }

    private func armHide() {
        hideTask?.cancel()
        hideTask = nil
        guard history.autoCollapse else { return }
        hideTask = Task { [weak self] in
            guard let interval = self?.history.collapseSeconds else { return }
            do {
                try await Task.sleep(for: .seconds(interval))
                // Give a drag time to finish even when its cursor has left the clipped card.
                while NSEvent.pressedMouseButtons & 1 != 0 ||
                        self?.layout?.acceptsMouse(at: NSEvent.mouseLocation) == true {
                    try await Task.sleep(for: .milliseconds(250))
                }
            } catch { return }
            self?.dismiss()
        }
    }

    private func startPointerPolling() {
        guard pointerPoll == nil else { return }
        // A click-through window cannot rely on receiving mouse movement.
        let poll = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateClickThrough() }
        }
        RunLoop.main.add(poll, forMode: .common)
        pointerPoll = poll
    }

    private func updateClickThrough() {
        // Let SwiftUI receive the full mouse sequence after a press on a card.
        if !panel.ignoresMouseEvents, NSEvent.pressedMouseButtons & 1 != 0 { return }
        let accepts = layout?.acceptsMouse(at: NSEvent.mouseLocation) == true
        if panel.ignoresMouseEvents == accepts { panel.ignoresMouseEvents = !accepts }
    }

    private func orderOut() {
        panel.orderOut(nil)
        panel.ignoresMouseEvents = true
        layout = nil
        host.rootView = ClipboardRail(history: history, layout: nil, touched: {}, dismiss: {}, paste: { _ in })
        pointerPoll?.invalidate()
        pointerPoll = nil
    }
}

struct ClipboardRailLayout: Equatable {
    static let spacing: CGFloat = 8
    static let inset: CGFloat = 8
    static let closeSize: CGFloat = 18
    static let panelHeight: CGFloat = 155
    let frame: CGRect
    let cardWidth: CGFloat
    let count: Int

    init?(screen: CGRect, visible: CGRect, notchHeight: CGFloat, island: CGRect, itemCount: Int) {
        guard !island.isEmpty, itemCount > 0 else { return nil }
        let availableRight = visible.maxX - island.maxX - 16
        let minimumCards = min(3, itemCount)
        let cardMinimum: CGFloat = 92
        let minWidth = cardMinimum * CGFloat(minimumCards) + Self.spacing * CGFloat(minimumCards - 1) + 2 * Self.inset
        let fitsBesideIsland = availableRight >= minWidth
        let available = fitsBesideIsland ? availableRight : visible.width - 16
        guard available >= minWidth else { return nil }
        let capacity = Int((available - 2 * Self.inset + Self.spacing) / (cardMinimum + Self.spacing))
        count = min(capacity, itemCount)
        let gaps = Self.spacing * CGFloat(count - 1)
        cardWidth = min(134, ((available - 2 * Self.inset - gaps) / CGFloat(count)).rounded(.down))
        let width = cardWidth * CGFloat(count) + gaps + 2 * Self.inset
        let x = visible.maxX - 8 - width
        let topEdge = min(visible.maxY, screen.maxY - max(24, notchHeight)) - 3
        let lowestTop = visible.minY + Self.panelHeight
        guard topEdge >= lowestTop else { return nil }
        let top = fitsBesideIsland ? topEdge : max(lowestTop, min(topEdge, island.minY - 8))
        frame = CGRect(x: x, y: top - Self.panelHeight, width: width, height: Self.panelHeight)
    }

    static func drop(at index: Int) -> CGFloat { index.isMultiple(of: 2) ? 14 : 24 }

    func acceptsMouse(at point: CGPoint) -> Bool {
        let close = CGRect(x: frame.maxX - Self.inset - Self.closeSize, y: frame.maxY - Self.closeSize,
                           width: Self.closeSize, height: Self.closeSize)
        if NotchGeometry.containsCursor(point, in: close) { return true }
        return (0..<count).contains { index in
            let x = frame.minX + Self.inset + CGFloat(index) * (cardWidth + Self.spacing)
            let y = frame.maxY - Self.closeSize - Self.drop(at: index) - 10
            let card = CGRect(x: x, y: y - HangingClipCard.cardHeight,
                              width: cardWidth, height: HangingClipCard.cardHeight)
            return NotchGeometry.containsCursor(point, in: card)
        }
    }
}

private struct ClipboardRail: View {
    let history: IslandClipboard
    let layout: ClipboardRailLayout?
    let touched: () -> Void
    let dismiss: () -> Void
    let paste: (IslandClipboard.Entry) -> Void

    var body: some View {
        if let layout {
            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: 6) {
                    Capsule()
                        .fill(.white.opacity(0.45))
                        .frame(height: 2)
                        .shadow(color: .black.opacity(0.8), radius: 2, y: 1)
                        .accessibilityHidden(true)
                    Button(action: dismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white.opacity(0.82))
                            .frame(width: ClipboardRailLayout.closeSize, height: ClipboardRailLayout.closeSize)
                            .background(Color(white: 0.15), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hide recent clipboard")
                    .help("Hide recent clipboard")
                }
                .frame(height: ClipboardRailLayout.closeSize)
                HStack(alignment: .top, spacing: ClipboardRailLayout.spacing) {
                    ForEach(Array(history.recentPasteboardEntries.prefix(layout.count).enumerated()), id: \.element.id) { index, entry in
                        HangingClipCard(entry: entry, history: history, drop: ClipboardRailLayout.drop(at: index),
                                        paste: { paste(entry) }, touched: touched)
                            .frame(width: layout.cardWidth)
                            .shadow(color: .black.opacity(0.50), radius: 5, y: 3)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, ClipboardRailLayout.inset)
            .frame(width: layout.frame.width, height: layout.frame.height, alignment: .top)
            .environment(\.colorScheme, .dark)
            .accessibilityLabel("Recent clipboard")
        }
    }
}
