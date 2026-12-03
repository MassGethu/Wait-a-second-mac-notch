import Foundation

/// Text or line-timed lyrics supplied by the user or their music library.
public struct LyricDocument: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public let text: String
        public let time: TimeInterval?
    }

    public let lines: [Line]
    public let isTimed: Bool

    public init?(text: String) {
        let timestamp = #/^\[([0-9]{1,3}):([0-5][0-9])(?:[.:]([0-9]{1,3}))?\]/#
        let metadata = #/^\[(ar|al|ti|au|by|re|ve|length|offset):([^\]]*)\]$/#
        let rawLines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard rawLines.count <= 4_096 else { return nil }

        var plain: [Line] = []
        var timed: [(text: String, time: TimeInterval)] = []
        var offsetMilliseconds = 0.0

        for rawLine in rawLines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if let tag = line.wholeMatch(of: metadata) {
                if tag.1 == "offset", let value = Int(tag.2), (-86_400_000...86_400_000).contains(value) {
                    offsetMilliseconds = Double(value)
                }
                continue
            }

            plain.append(Line(text: line, time: nil))
            var remaining = line[...]
            var times: [TimeInterval] = []
            while let match = remaining.prefixMatch(of: timestamp),
                  let minutes = Double(match.1), let seconds = Double(match.2) {
                let fraction = match.3.flatMap { Double("0." + $0) } ?? 0
                times.append(minutes * 60 + seconds + fraction)
                remaining = remaining[match.range.upperBound...]
            }
            let lyric = remaining.trimmingCharacters(in: .whitespaces)
            timed.append(contentsOf: times.map { (lyric, $0) })
            guard timed.count <= 4_096 else { return nil }
        }

        if timed.contains(where: { !$0.text.isEmpty }) {
            // A positive LRC offset advances every line by that many milliseconds.
            lines = timed.sorted { $0.time < $1.time }.map { text, time in
                Line(text: text, time: time - offsetMilliseconds / 1_000)
            }
            isTimed = true
        } else {
            guard let first = plain.firstIndex(where: { !$0.text.isEmpty }),
                  let last = plain.lastIndex(where: { !$0.text.isEmpty }) else { return nil }
            lines = Array(plain[first...last])
            isTimed = false
        }
    }

    /// Index of the latest scheduled line at the playback position, including after a backward seek.
    public func activeLine(at seconds: TimeInterval) -> Int? {
        guard isTimed, seconds.isFinite else { return nil }
        var lower = lines.startIndex
        var upper = lines.endIndex
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if let time = lines[middle].time, time <= seconds {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower > lines.startIndex ? lower - 1 : nil
    }
}
