import AppKit
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

extension View {
    func fileShelfDropTarget(store: FileShelfStore, onAccepted: @escaping () -> Void) -> some View {
        onDrop(of: [.fileURL], delegate: FileShelfDrop(store: store, onAccepted: onAccepted))
    }
}

private struct FileShelfDrop: DropDelegate {
    let store: FileShelfStore
    let onAccepted: () -> Void

    func dropEntered(info: DropInfo) {
        store.targeted = true
    }

    func dropExited(info: DropInfo) { store.targeted = false }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }

    func performDrop(info: DropInfo) -> Bool {
        store.targeted = false
        let providers = info.itemProviders(for: [.fileURL])
        guard !providers.isEmpty else { return false }

        // Start loading each representation during the drop. Providers can finish out of order.
        let pending = PendingShelfDrop(count: providers.count, store: store, onAccepted: onAccepted)
        for (index, provider) in providers.enumerated() {
            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                let url = data.flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                Task { @MainActor in pending.receive(url, at: index) }
            }
        }
        return true
    }
}

/// Each provider can call back on a different queue. Commit the drop once all results arrive.
@MainActor private final class PendingShelfDrop {
    private var ordered: [URL?]
    private var remaining: Int
    private let store: FileShelfStore
    private let onAccepted: () -> Void

    init(count: Int, store: FileShelfStore, onAccepted: @escaping () -> Void) {
        ordered = Array(repeating: nil, count: count)
        remaining = count
        self.store = store
        self.onAccepted = onAccepted
    }

    func receive(_ url: URL?, at index: Int) {
        ordered[index] = url
        remaining -= 1
        if remaining == 0 {
            let urls = ordered.compactMap { $0 }.filter(\.isFileURL)
            store.acceptDrop(urls, providerCount: ordered.count)
            if !urls.isEmpty { onAccepted() }
        }
    }
}

struct FileShelfView: View {
    let store: FileShelfStore
    @State private var inspectedFile: URL?
    @Environment(\.islandReduceMotion) private var reduceMotion
    private let accent = Color(red: 0.50, green: 0.86, blue: 0.76)

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text("File shelf")
                    .font(.system(size: 13, weight: .semibold))
                if !store.urls.isEmpty {
                    Text("\(store.urls.count)")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(accent)
                        .accessibilityLabel("\(store.urls.count) items")
                }
                Spacer()
                if !store.urls.isEmpty {
                    Menu {
                        Button("Clear Unpinned") { store.clear(keepingPinned: true) }
                            .disabled(store.urls.allSatisfy { store.isPinned($0) })
                        Button("Clear All References") { store.clear(keepingPinned: false) }
                    } label: {
                        headerIcon("xmark.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel("Clear shelf")
                    .help("Clear file references")
                }
                Button(action: store.chooseFiles) { headerIcon("plus") }
                .buttonStyle(.plain)
                .accessibilityLabel("Add files to shelf")
                .help("Choose files or folders")
            }

            Group {
                if let file = inspectedFile, store.urls.contains(file), !store.targeted {
                    ShelfFileInfo(url: file, store: store) { inspectedFile = nil }
                        .id(file)
                } else if store.urls.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: store.targeted ? "tray.and.arrow.down.fill" : "tray.and.arrow.down")
                            .font(.system(size: 25, weight: .light))
                            .foregroundStyle(accent)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.targeted ? "Release to add" : "Drop files here")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Drag them out when you need them.")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 8) {
                            ForEach(store.urls, id: \.self) { file in
                                ShelfFileTile(url: file, store: store, accent: accent) { inspectedFile = file }
                            }
                        }
                        .padding(.horizontal, 6)
                    }
                    .scrollIndicators(.automatic)
                }
            }
            .frame(height: 76)
            .background(accent.opacity(store.targeted ? 0.13 : 0.045), in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(accent.opacity(store.targeted ? 0.8 : 0.27),
                                  style: StrokeStyle(lineWidth: 1, dash: store.urls.isEmpty ? [4, 4] : []))
                    .allowsHitTesting(false)
            }

            if let message = store.message {
                Label(message, systemImage: "info.circle")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: store.targeted)
        .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.9), value: store.urls)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: inspectedFile)
        .onChange(of: store.urls) { _, files in
            if let inspectedFile, !files.contains(inspectedFile) { self.inspectedFile = nil }
        }
    }

    private func headerIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .frame(width: 28, height: 22)
            .background(.white.opacity(0.09), in: Capsule())
            .contentShape(Rectangle())
    }
}

private struct ShelfFileTile: View {
    let url: URL
    let store: FileShelfStore
    let accent: Color
    let showInfo: () -> Void
    @State private var thumbnail: NSImage?
    @State private var hovered = false
    @State private var available = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        tile
        .overlay { FileShelfDragSource(store: store, url: url, onClick: showInfo) }
        .contextMenu {
            Button("Open", systemImage: "arrow.up.right") { store.open(url) }.disabled(!available)
            Button("Show in Finder", systemImage: "magnifyingglass") { store.reveal(url) }.disabled(!available)
            Button("File Information", systemImage: "info.circle", action: showInfo)
            Divider()
            Button(store.isPinned(url) ? "Unpin" : "Pin to Shelf", systemImage: store.isPinned(url) ? "pin.slash" : "pin") {
                store.togglePin(url)
            }.disabled(!available && !store.isPinned(url))
            Button("Remove from Shelf", systemImage: "minus.circle") { store.remove(url) }
        }
        .task(id: url) { await loadThumbnail() }
    }

    private var tile: some View {
        Button(action: showInfo) {
            thumbnailCard
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(available ? "\(url.lastPathComponent)\nClick for details or drag to another app." : "\(url.lastPathComponent) is unavailable.")
        .accessibilityLabel(url.lastPathComponent)
        .accessibilityValue(availabilityDescription)
        .accessibilityAction(named: "Open") { store.open(url) }
        .accessibilityAction(named: "Show in Finder") { store.reveal(url) }
        .accessibilityAction(named: store.isPinned(url) ? "Unpin" : "Pin to Shelf") { store.togglePin(url) }
        .accessibilityAction(named: "Remove from Shelf") { store.remove(url) }
    }

    private var availabilityDescription: String {
        [store.isPinned(url) ? "Pinned" : nil, available ? nil : "Unavailable"]
            .compactMap { $0 }.joined(separator: ", ")
    }

    private var thumbnailCard: some View {
        VStack(spacing: 4) {
            Group {
                if !available {
                    Image(systemName: "doc.badge.questionmark").font(.system(size: 23, weight: .light))
                } else if let thumbnail {
                    Image(nsImage: thumbnail).resizable().interpolation(.high).scaledToFit()
                } else {
                    Image(systemName: "doc").font(.system(size: 23, weight: .light))
                }
            }
            .frame(width: 50, height: 34)
            .clipShape(RoundedRectangle(cornerRadius: 3))

            Text(url.lastPathComponent)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .foregroundStyle(.white.opacity(available ? 0.90 : 0.60))
        .frame(width: 82, height: 63)
        .background(.white.opacity(hovered ? 0.12 : 0.055), in: RoundedRectangle(cornerRadius: 9))
        .overlay(alignment: .topTrailing) {
            if store.isPinned(url) {
                Image(systemName: "pin.fill")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(accent)
                    .padding(6)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }

    private func loadThumbnail() async {
        guard let details = ShelfFileMetadata(url: url) else { return }
        available = true
        if let cached = store.thumbnails.object(forKey: url as NSURL) {
            thumbnail = cached
            return
        }
        thumbnail = NSWorkspace.shared.icon(forFile: url.path)
        guard !details.isDirectory else { return }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 50, height: 34),
                                                   scale: scale, representationTypes: .thumbnail)
        guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request),
              !Task.isCancelled else { return }
        let image = representation.nsImage
        store.thumbnails.setObject(image, forKey: url as NSURL)
        thumbnail = image
    }
}

private struct ShelfFileInfo: View {
    let url: URL
    let store: FileShelfStore
    let close: () -> Void
    @State private var metadata: ShelfFileMetadata?
    @State private var icon: NSImage?

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let icon { Image(nsImage: icon).resizable().scaledToFit() }
                else { Image(systemName: "doc.badge.questionmark").font(.title3) }
            }
            .frame(width: 32, height: 32)
            .overlay { FileShelfDragSource(store: store, url: url, onClick: {}) }
            .help("Drag the original file to Finder or another app.")
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(url.lastPathComponent)
                    .font(.system(size: 13, weight: .semibold))
                Text(description)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                Text(url.deletingLastPathComponent().path(percentEncoded: false))
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.55))
                    .truncationMode(.middle)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)

            detailButton("Open original", symbol: "arrow.up.right") { store.open(url) }
                .disabled(metadata == nil)
            detailButton("Close file details", symbol: "xmark", action: close)
        }
        .padding(.horizontal, 12)
        .help(url.path(percentEncoded: false))
        .task(id: url) {
            metadata = ShelfFileMetadata(url: url)
            if metadata != nil { icon = NSWorkspace.shared.icon(forFile: url.path) }
        }
    }

    private func detailButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 30, height: 32)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .help(title)
    }

    private var description: String {
        guard let metadata else { return "Original item unavailable" }
        return [metadata.kind, metadata.bytes.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) },
                metadata.modified.map { $0.formatted(date: .abbreviated, time: .shortened) }]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
