import Foundation
import IslandCore

enum LRCLIBLyrics {
    enum Result {
        case match(LyricDocument), noMatch, failed
    }

    struct Candidate: Decodable {
        let trackName: String
        let artistName: String
        let albumName: String?
        let duration: Double?
        let syncedLyrics: String?
    }

    private static let session = URLSession(configuration: .ephemeral)

    static func lookup(_ track: NowPlaying) async -> Result {
        guard let lead = track.artist.split(whereSeparator: { ",&;".contains($0) }).first else { return .noMatch }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "lrclib.net"
        components.path = "/api/search"
        components.queryItems = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: lead.trimmingCharacters(in: .whitespacesAndNewlines))
        ]
        guard let url = components.url else { return .failed }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue("WaitaSecondIsland/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return .failed }
            var data = Data()
            for try await byte in bytes {
                guard data.count < 1_048_576 else { return .failed }
                data.append(byte)
            }
            let candidates = try JSONDecoder().decode([Candidate].self, from: data)
            return bestMatch(candidates, for: track).map(Result.match) ?? .noMatch
        } catch {
            return .failed
        }
    }

    static func bestMatch(_ candidates: [Candidate], for track: NowPlaying) -> LyricDocument? {
        guard track.duration.isFinite, track.duration > 0 else { return nil }
        let title = normalized(track.title)
        let artist = normalized(track.artist)
        let lead = normalized(String(track.artist.split(whereSeparator: { ",&;".contains($0) }).first ?? ""))
        let album = normalizedAlbum(track.album)
        guard !title.isEmpty, !artist.isEmpty else { return nil }
        var best: (document: LyricDocument, albumMatch: Bool, difference: Double)?
        for candidate in candidates {
            let albumMatch = !album.isEmpty && normalizedAlbum(candidate.albumName ?? "") == album
            let candidateArtist = normalized(candidate.artistName)
            guard normalized(candidate.trackName) == title,
                  candidateArtist == artist || (albumMatch && candidateArtist == lead),
                  let duration = candidate.duration,
                  abs(duration - track.duration) <= 2,
                  let text = candidate.syncedLyrics,
                  let document = LyricDocument(text: text), document.isTimed else { continue }
            let difference = abs(duration - track.duration)
            if let best, (best.albumMatch && !albumMatch || best.albumMatch == albumMatch && best.difference <= difference) {
                continue
            }
            best = (document, albumMatch, difference)
        }
        return best?.document
    }

    private static func normalized(_ value: String) -> String {
        value.lowercased().precomposedStringWithCanonicalMapping.unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) || CharacterSet.nonBaseCharacters.contains($0)
        }.map(String.init).joined()
    }

    private static func normalizedAlbum(_ value: String) -> String {
        let album = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized(album.lowercased().hasSuffix(" - single") ? String(album.dropLast(9)) : album)
    }
}
