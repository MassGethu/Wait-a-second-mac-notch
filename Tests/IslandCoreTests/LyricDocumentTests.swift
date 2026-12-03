import IslandCore
import Testing

@Test func lyricTimingSortsStampsAndFollowsBackwardSeeks() throws {
    let document = try #require(LyricDocument(text: """
        [ar:Example Artist]
        [00:08.50][00:19.05] Chorus
        [00:02.500] First line
        [00:04.25]
        [offset:+250]
        """))

    #expect(document.isTimed)
    #expect(document.lines.map(\.text) == ["First line", "", "Chorus", "Chorus"])
    #expect(document.activeLine(at: 2.249) == nil)
    #expect(document.activeLine(at: 2.25) == 0)
    #expect(document.activeLine(at: 7) == 1)
    #expect(document.activeLine(at: 8.25) == 2)
    #expect(document.activeLine(at: 19) == 3)
    #expect(document.activeLine(at: 3) == 0)
    #expect(document.activeLine(at: .infinity) == nil)
}

@Test func lyricTextPreservesVerseBreaksAndRejectsEmptyDocuments() throws {
    let document = try #require(LyricDocument(text: "\nOpening\r\n\r\n[Chorus]\r\nLast line\n"))
    #expect(!document.isTimed)
    #expect(document.lines.map(\.text) == ["Opening", "", "[Chorus]", "Last line"])
    #expect(document.activeLine(at: 99) == nil)
    #expect(LyricDocument(text: " \n[ar:Example Artist]\n") == nil)
    #expect(LyricDocument(text: String(repeating: "line\n", count: 4_100)) == nil)
}
