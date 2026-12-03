import AppKit
import SwiftUI

/// AppKit owns the complete drag, including when the pointer leaves the nonactivating panel.
/// The SwiftUI button below remains the keyboard/accessibility action and context-menu owner.
struct FileShelfDragSource: NSViewRepresentable {
    let store: FileShelfStore
    let url: URL
    let onClick: () -> Void

    func makeNSView(context: Context) -> FileShelfDragView { FileShelfDragView() }

    func updateNSView(_ view: FileShelfDragView, context: Context) {
        view.makeItem = { store.draggingItem(for: url) }
        view.onClick = onClick
        view.onDraggingChanged = { store.isDragging = $0 }
    }
}

final class FileShelfDragView: NSView, NSDraggingSource {
    var makeItem: () -> NSDraggingItem? = { nil }
    var onClick: () -> Void = {}
    var onDraggingChanged: (Bool) -> Void = { _ in }
    private var mouseDownPoint: NSPoint?
    private var dragged = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Let the existing SwiftUI context menu receive secondary clicks.
        if let event = NSApp.currentEvent,
           event.type == .rightMouseDown || event.type == .rightMouseUp ||
           (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) { return nil }
        return super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = event.locationInWindow
        dragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !dragged, let start = mouseDownPoint,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) >= 4,
              let item = makeItem() else { return }
        dragged = true
        mouseDownPoint = nil
        let point = convert(event.locationInWindow, from: nil)
        let frame = NSRect(x: point.x - 24, y: point.y - 24, width: 48, height: 48)
        item.draggingFrame = frame
        onDraggingChanged(true)
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    override func mouseUp(with event: NSEvent) {
        if mouseDownPoint != nil, !dragged { onClick() }
        mouseDownPoint = nil
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy // The shelf owns references, never the original files.
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDraggingChanged(false)
        mouseDownPoint = nil
        // Do not remove the reference, whether the drop succeeded or was cancelled.
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}
