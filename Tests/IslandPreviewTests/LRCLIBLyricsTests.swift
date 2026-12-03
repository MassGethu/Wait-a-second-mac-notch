import Foundation
import Testing
@testable import WaitaSecondIsland

struct LRCLIBLyricsTests {
    @Test func selectsTimedLyricsForMatchingRecording() {
        let track = NowPlaying(source: .music, title: "Example Song", artist: "First Singer, Second Singer",
                               album: "Example Song - Single", playing: false, position: 10, duration: 215,
                               sampled: .now, trackID: "test", artworkURL: nil)
        func candidate(_ artist: String, _ album: String, _ duration: Double, _ lyrics: String) -> LRCLIBLyrics.Candidate {
            .init(trackName: "Example Song", artistName: artist, albumName: album, duration: duration, syncedLyrics: lyrics)
        }
        let candidates = [
            candidate("Another Singer", "Example Song", 215, "[00:01.00] Cover"),
            candidate("First Singer & Second Singer", "Example Song", 223, "[00:01.00] Other recording"),
            candidate("First Singer & Second Singer", "Example Song", 215, "Untimed text"),
            candidate("First Singer & Second Singer", "Compilation", 215, "[00:02.00] Compilation"),
            candidate("First Singer", "Compilation", 215, "[00:03.00] Incomplete credit"),
            candidate("First Singer", "Example Song", 214, "[00:03.00] Single")
        ]

        #expect(LRCLIBLyrics.bestMatch(candidates, for: track)?.lines.first?.text == "Single")
        #expect(LRCLIBLyrics.bestMatch(Array(candidates.prefix(3)), for: track) == nil)
    }
}
