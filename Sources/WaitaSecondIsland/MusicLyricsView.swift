import AppKit
import IslandCore
import SwiftUI

struct MusicLyricsView: View {
    let lyrics: MusicLyrics
    let track: NowPlaying
    let accent: Color
    @State private var isReadingMusic = false
    @State private var followsPlayback = true
    @State private var retry = 0
    @State private var onlineError: String?
    @Environment(\.islandReduceMotion) private var reduceMotion

    var body: some View {
        let entry = lyrics.entry(for: track.key)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text("Lyrics").font(.system(size: 12, weight: .semibold))
                if let entry {
                    Text(entry.source.title)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.64))
                }
                Spacer(minLength: 0)
                if entry?.document.isTimed == true {
                    Button { followsPlayback.toggle() } label: {
                        Label("Follow", systemImage: "location")
                            .labelStyle(.iconOnly)
                            .foregroundStyle(followsPlayback ? accent : .secondary)
                    }
                    .accessibilityLabel("Follow playback")
                    .accessibilityAddTraits(followsPlayback ? .isSelected : [])
                    .help(followsPlayback ? "Stop following playback" : "Follow playback")
                }
                Button { lyrics.chooseFile(for: track.key) } label: {
                    Label("Import", systemImage: "folder.badge.plus")
                }
                .accessibilityLabel("Import lyrics")
                .disabled(lyrics.isImporting(track.key))
                .help("Import lyrics from a text or LRC file")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .padding(.horizontal, 14)

            if let entry {
                reader(entry.document)
            } else {
                let waiting = isReadingMusic || lyrics.isImporting(track.key)
                VStack(alignment: .leading, spacing: 4) {
                    Text(waiting ? "Loading lyrics…" : "Lyrics unavailable")
                        .font(.system(size: 13, weight: .medium))
                    if !waiting, lyrics.error(for: track.key) == nil {
                        Text(onlineError ?? unavailableReason)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.64))
                        HStack {
                            if track.source == .music {
                                Button("Open Music") {
                                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
                                        NSWorkspace.shared.open(url)
                                    }
                                }
                            }
                            Button("Retry") { retry += 1 }
                        }.controlSize(.small)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
                .padding(.horizontal, 14)
            }
            if let error = lyrics.error(for: track.key) {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2)
                    .padding(.horizontal, 14)
            }
        }
        .padding(.vertical, 9)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(accent.opacity(0.055).gradient)
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.09)) }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .task(id: retry) {
            guard entry == nil else { return }
            isReadingMusic = true
            onlineError = nil
            defer { isReadingMusic = false }
            if track.source == .music { await lyrics.fetchFromMusic(for: track) }
            guard !Task.isCancelled, lyrics.entry(for: track.key) == nil,
                  track.duration > 0, !track.artist.isEmpty else { return }
            onlineError = await lyrics.fetchSyncedLyrics(for: track)
        }
    }

    private var unavailableReason: String {
        if lyrics.status(for: track.key) == .permissionDenied {
            return "Allow Wait a Second Island to control Music under Privacy & Security → Automation, then retry."
        }
        if lyrics.status(for: track.key) == .trackChanged { return "The song changed while Music was replying. Try again." }
        if track.source == .music { return "Open the Lyrics panel in Music or import a lyrics file." }
        return "Import a .txt or .lrc file for this track."
    }

    private func reader(_ document: LyricDocument) -> some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !track.playing || !document.isTimed)) { context in
            let active = document.activeLine(at: track.elapsed(at: max(track.sampled, context.date)))
            let followTarget = followsPlayback && document.isTimed ? active ?? document.lines.startIndex : nil
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(document.lines.indices, id: \.self) { index in
                            lyricLine(document.lines[index], index: index, active: active, timed: document.isTimed)
                                .id(index)
                        }
                    }
                    .frame(maxWidth: 590, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, 20)
                    .padding(.vertical, document.isTimed ? 39 : 8)
                }
                .scrollIndicators(.hidden)
                .mask {
                    if document.isTimed {
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.14),
                            .init(color: .black, location: 0.84),
                            .init(color: .clear, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                    } else {
                        Rectangle()
                    }
                }
                .onChange(of: followTarget, initial: true) { previous, target in
                    guard let target else { return }
                    if reduceMotion || previous == target {
                        proxy.scrollTo(target, anchor: .center)
                    } else {
                        withAnimation(.smooth(duration: 0.48)) {
                            proxy.scrollTo(target, anchor: .center)
                        }
                    }
                }
                .onChange(of: document) { _, _ in
                    proxy.scrollTo(followTarget ?? document.lines.startIndex, anchor: document.isTimed ? .center : .top)
                }
            }
        }
    }

    private func lyricLine(_ line: LyricDocument.Line, index: Int, active: Int?, timed: Bool) -> some View {
        let current = index == active && !line.text.isEmpty
        let opacity = !timed || current ? 1.0 : index < (active ?? 0) ? 0.36 : 0.57
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            if timed {
                Circle()
                    .fill(accent)
                    .frame(width: 5, height: 5)
                    .opacity(current ? 1 : 0)
                    .alignmentGuide(.firstTextBaseline) { $0.height + 2 }
                    .accessibilityHidden(true)
            }
            Text(line.text.isEmpty ? " " : line.text)
                .font(.system(size: timed ? 24 : 17, weight: timed ? .bold : .medium))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.white.opacity(opacity))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.26), value: current)
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}
