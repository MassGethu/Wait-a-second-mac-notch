import AppKit
import Testing
@testable import WaitaSecondIsland

private let pasteboardAvailable = ConditionTrait.enabled("Requires the AppKit pasteboard service") {
    await MainActor.run {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        return board.setString("Pasteboard test probe", forType: .string)
    }
}

@MainActor
@Test(pasteboardAvailable) func floatingClipboardTriggersAfterThirdDistinctCopyAndUsesRecentOrder() async throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let clipboard = IslandClipboard(defaults: nil, board: board)
    var appearances = 0
    clipboard.onRecentPasteboardBurst = { appearances += 1 }

    func capture(_ text: String) throws {
        board.clearContents()
        try #require(board.setString(text, forType: .string))
        clipboard.capture()
    }

    try capture("First")
    try capture("Second")
    try capture("First")
    #expect(appearances == 0)
    #expect(clipboard.recentPasteboardEntries.map(\.payload) == [.text("First"), .text("Second")])

    try capture("Third")
    #expect(appearances == 1)
    #expect(clipboard.recentPasteboardEntries.map(\.payload) == [.text("Third"), .text("First"), .text("Second")])
    let third = try #require(clipboard.recentPasteboardEntries.first)
    let provider = try #require(clipboard.dragProvider(for: third))
    #expect(provider.hasItemConformingToTypeIdentifier("public.plain-text"))
    let droppedText = await withCheckedContinuation { continuation in
        _ = provider.loadObject(ofClass: NSString.self) { object, _ in
            continuation.resume(returning: (object as? NSString).map { $0 as String })
        }
    }
    #expect(droppedText == "Third")
    clipboard.copy(third)
    clipboard.capture()
    #expect(appearances == 1)
    try capture("Third")
    #expect(appearances == 2)

    try capture("First")
    #expect(appearances == 3)

    clipboard.clear(keepingPins: false)
    try capture("Fresh")
    #expect(appearances == 3)
    #expect(clipboard.recentPasteboardEntries.map(\.payload) == [.text("Fresh")])
}

@Test func floatingClipboardLaysOutBesideIslandWithClickThroughGaps() throws {
    let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
    let island = CGRect(x: 350, y: 710, width: 748, height: 246)
    let layout = try #require(ClipboardRailLayout(screen: screen, visible: screen, notchHeight: 32, island: island, itemCount: 4))
    #expect(layout.count == 3)
    #expect(layout.frame.minX > island.maxX)
    #expect(layout.frame.maxX == screen.maxX - 8)
    let expandedIsland = CGRect(x: 350, y: 710, width: 920, height: 246)
    let below = try #require(ClipboardRailLayout(screen: screen, visible: screen, notchHeight: 32, island: expandedIsland, itemCount: 4))
    #expect(below.frame.maxX == screen.maxX - 8)
    #expect(below.frame.maxY < expandedIsland.minY)

    let shortScreen = CGRect(x: 0, y: 0, width: 900, height: 500)
    let tallIsland = CGRect(x: 60, y: 100, width: 820, height: 400)
    let clamped = try #require(ClipboardRailLayout(screen: shortScreen, visible: shortScreen, notchHeight: 32, island: tallIsland, itemCount: 4))
    #expect(clamped.frame.maxX == shortScreen.maxX - 8)
    #expect(shortScreen.contains(clamped.frame))
    #expect(layout.frame.maxY < screen.maxY - 32)
    #expect(!layout.acceptsMouse(at: CGPoint(x: layout.frame.midX, y: layout.frame.minY + 1)))
    #expect(layout.acceptsMouse(at: CGPoint(x: layout.frame.minX + 15, y: layout.frame.minY + 60)))
    #expect(!layout.acceptsMouse(at: CGPoint(x: layout.frame.minX + layout.cardWidth + 11,
                                           y: layout.frame.minY + 60)))
}

@MainActor
@Test(pasteboardAvailable) func clipboardCapturesRealRepresentationsButSkipsPrivateItems() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let history = IslandClipboard(defaults: nil, board: board)

    let secret = NSPasteboardItem()
    secret.setString("sample concealed content", forType: .string)
    secret.setString("", forType: .init("org.nspasteboard.ConcealedType"))
    board.clearContents()
    try #require(board.writeObjects([secret]))
    history.capture()
    #expect(history.entries.isEmpty)

    board.clearContents()
    try #require(board.setString("https://example.test/notes?show=all", forType: .string))
    history.capture()
    let clip = try #require(history.entries.first)
    guard case .link(let url) = clip.payload else {
        Issue.record("Expected an HTTP(S) URL to become a link")
        return
    }
    #expect(url.host == "example.test")
    #expect(history.dragProvider(for: clip) != nil)
    history.copy(clip)
    #expect(board.string(forType: .URL) == url.absoluteString)
    #expect(board.string(forType: .string) == url.absoluteString)
    history.capture()
    #expect(history.entries.count == 1)

    board.clearContents()
    try #require(board.setString("https://example-user:password@example.test/", forType: .string))
    history.capture()
    #expect(history.entries.count == 1)

    history.monitoring = false
    board.clearContents()
    try #require(board.setString("Ignored while disabled", forType: .string))
    history.capture()
    #expect(history.entries.count == 1)
}

@MainActor
@Test(pasteboardAvailable) func clipboardHistoryBoundsUnpinnedItemsAndPersistsOnlyOptedInPins() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let files = FileManager.default
    let directory = files.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? files.removeItem(at: directory) }
    let archive = directory.appending(path: "pins.plist")
    let history = IslandClipboard(defaults: nil, board: board, storageURL: archive)
    history.historyLimit = 12
    let start = Date(timeIntervalSince1970: 1_700_000_000)

    for index in 0..<16 {
        board.clearContents()
        try #require(board.setString("Clip \(index)", forType: .string))
        history.capture(now: start.addingTimeInterval(Double(index)))
        if index == 0 { history.togglePin(try #require(history.entries.first)) }
    }
    let pin = try #require(history.entries.first)
    #expect(pin.payload == .text("Clip 0"))
    #expect(pin.pinned)
    #expect(history.entries.count == 12)
    #expect(history.entries.last?.payload == .text("Clip 5"))
    #expect(!files.fileExists(atPath: archive.path))

    history.setPersistsPins(true)
    #expect(history.persistsPins)
    #expect(files.fileExists(atPath: archive.path))
    let fileMode = try files.attributesOfItem(atPath: archive.path)[.posixPermissions] as? NSNumber
    #expect(fileMode?.intValue == 0o600)
    let directoryMode = try files.attributesOfItem(atPath: directory.path)[.posixPermissions] as? NSNumber
    #expect(directoryMode?.intValue == 0o700)

    let defaults = try #require(UserDefaults(suiteName: "ClipboardTests.\(UUID())"))
    defaults.register(defaults: ["island.clipboard.persistPins": true])
    let restored = IslandClipboard(defaults: defaults, board: board, storageURL: archive)
    #expect(restored.message == nil)
    #expect(restored.entries == [pin])

    history.clear(keepingPins: true)
    #expect(history.entries == [pin])
    history.remove(pin)
    #expect(history.entries.isEmpty)
    #expect(!files.fileExists(atPath: archive.path))
}
