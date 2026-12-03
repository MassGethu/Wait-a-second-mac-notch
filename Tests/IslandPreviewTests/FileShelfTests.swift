import Foundation
import AppKit
import Testing
@testable import WaitaSecondIsland

@MainActor @Test func shelfAddsFileReferencesInOrderAndKeepsOnlyPinsAfterRestart() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "outline.txt")
    let folder = directory.appending(path: "Research", directoryHint: .isDirectory)
    let duplicateFolder = directory.appending(path: "Research", directoryHint: .notDirectory)
    try Data("outline".utf8).write(to: file)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    let storageURL = directory.appending(path: "shelf/pins.json")

    let store = FileShelfStore(storageURL: storageURL)
    try #require(store.message == nil)
    #expect(store.add([file, folder, file, duplicateFolder, URL(string: "https://example.com")!]) == 2)
    #expect(store.urls == [file.standardizedFileURL, folder.standardizedFileURL])

    store.togglePin(file.standardizedFileURL)
    #expect(store.isPinned(file.standardizedFileURL))
    let reopened = FileShelfStore(storageURL: storageURL)
    let pin = try #require(reopened.urls.first)
    #expect(reopened.urls.count == 1)
    #expect(pin.lastPathComponent == file.lastPathComponent)
    #expect(reopened.isPinned(pin))
    #expect(try Data(contentsOf: pin) == Data("outline".utf8))

    store.clear(keepingPinned: true)
    #expect(store.urls == [file.standardizedFileURL])
    store.clear(keepingPinned: false)
    #expect(FileShelfStore(storageURL: storageURL).urls.isEmpty)
    #expect(FileManager.default.fileExists(atPath: file.path))
    #expect(FileManager.default.fileExists(atPath: folder.path))
}

@MainActor @Test func failedShelfPinWriteKeepsTheTemporaryReference() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "paper.txt")
    try Data("paper".utf8).write(to: file)
    let store = FileShelfStore(storageURL: directory)

    store.add([file])
    store.togglePin(file.standardizedFileURL)
    #expect(!store.isPinned(file.standardizedFileURL))
    #expect(store.urls == [file.standardizedFileURL])
    #expect(store.message != nil)
    #expect(try Data(contentsOf: file) == Data("paper".utf8))
}

@MainActor @Test func missingShelfReferencesCanBeRemovedAfterRestart() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "essay.txt")
    let storageURL = directory.appending(path: "shelf/pins.json")
    try Data("notes".utf8).write(to: file)
    #expect(ShelfFileMetadata(url: file)?.bytes == 5)
    #expect(ShelfFileMetadata(url: directory)?.isDirectory == true)

    let store = FileShelfStore(storageURL: storageURL)
    store.add([file])
    store.togglePin(file.standardizedFileURL)
    try FileManager.default.removeItem(at: file)

    let reopened = FileShelfStore(storageURL: storageURL)
    let pin = try #require(reopened.urls.first)
    #expect(ShelfFileMetadata(url: pin) == nil)
    reopened.remove(pin)
    #expect(reopened.urls.isEmpty)
    #expect(FileShelfStore(storageURL: storageURL).urls.isEmpty)
}


@MainActor @Test func shelfDragExportsOriginalFileAndFolderURLsWithoutMovingThem() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "a file #1.txt")
    let folder = directory.appending(path: "A Folder", directoryHint: .isDirectory)
    try Data("original".utf8).write(to: file)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    let store = FileShelfStore(storageURL: directory.appending(path: "pins.json"))
    store.add([file, folder])
    for url in [file, folder] {
        let item = try #require(store.draggingItem(for: url))
        let writer = try #require(item.item as? NSURL)
        #expect(writer.isFileURL)
        #expect(writer.absoluteString == (url as NSURL).absoluteString)
        #expect(item.draggingFrame.size == NSSize(width: 48, height: 48))
    }
    #expect(store.urls.count == 2)
    #expect(try Data(contentsOf: file) == Data("original".utf8))
    #expect(FileManager.default.fileExists(atPath: folder.path))
    try FileManager.default.removeItem(at: file)
    #expect(store.draggingItem(for: file) == nil)
    #expect(store.message != nil)
    #expect(store.draggingItem(for: URL(string: "https://example.test")!) == nil)
}

@MainActor @Test func shelfNativeDragSourcePreservesClickAndUsesDragThreshold() throws {
    let view = FileShelfDragView(frame: NSRect(x: 0, y: 0, width: 82, height: 63))
    var clicks = 0
    var requests = 0
    view.onClick = { clicks += 1 }
    view.makeItem = { requests += 1; return nil }
    func event(_ type: NSEvent.EventType, x: CGFloat) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 20),
            modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1))
    }
    view.mouseDown(with: try event(.leftMouseDown, x: 10))
    view.mouseDragged(with: try event(.leftMouseDragged, x: 12))
    #expect(requests == 0)
    view.mouseUp(with: try event(.leftMouseUp, x: 12))
    #expect(clicks == 1)
    view.mouseDown(with: try event(.leftMouseDown, x: 10))
    view.mouseDragged(with: try event(.leftMouseDragged, x: 20))
    #expect(requests == 1)
    #expect(view.acceptsFirstMouse(for: nil))
}
