import AppKit
import Observation
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// A shelf keeps references to the original files for this run of the app.
@MainActor @Observable
final class FileShelfStore {
    private(set) var urls: [URL] = []
    fileprivate var targeted = false
    @ObservationIgnored fileprivate let thumbnails = NSCache<NSURL, NSImage>()

    @discardableResult
    func add(_ incoming: [URL]) -> Int {
        var seen = Set(urls)
        let additions = incoming.compactMap { url -> URL? in
            guard url.isFileURL else { return nil }
            let file = url.standardizedFileURL
            return seen.insert(file).inserted ? file : nil
        }
        urls.append(contentsOf: additions)
        return additions.count
    }

    func remove(_ url: URL) {
        urls.removeAll { $0 == url }
        thumbnails.removeObject(forKey: url as NSURL)
    }

    fileprivate func chooseFiles() {
        let panel = NSOpenPanel()
        panel.prompt = "Add to Shelf"
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.begin { [weak self] result in
            if result == .OK { self?.add(panel.urls) }
        }
    }
}

extension View {
    /// Attach to the visible island so Finder can open the shelf even while it is collapsed.
    func fileShelfDropTarget(store: FileShelfStore, onEnter: @escaping () -> Void) -> some View {
        onDrop(of: [.fileURL], delegate: FileShelfDrop(store: store, onEnter: onEnter))
    }
}

private struct FileShelfDrop: DropDelegate {
    let store: FileShelfStore
    let onEnter: () -> Void

    func dropEntered(info: DropInfo) {
        store.targeted = true
        onEnter()
    }

    func dropExited(info: DropInfo) { store.targeted = false }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }

    func performDrop(info: DropInfo) -> Bool {
        store.targeted = false
        let providers = info.itemProviders(for: [.fileURL])
        guard !providers.isEmpty else { return false }

        // Start loading each representation during the drop. Providers can finish out of order.
        let pending = PendingShelfDrop(count: providers.count, store: store)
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

    init(count: Int, store: FileShelfStore) {
        ordered = Array(repeating: nil, count: count)
        remaining = count
        self.store = store
    }

    func receive(_ url: URL?, at index: Int) {
        ordered[index] = url
        remaining -= 1
        if remaining == 0 { store.add(ordered.compactMap { $0 }) }
    }
}

struct FileShelfView: View {
    let store: FileShelfStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                Button(action: store.chooseFiles) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 25, height: 22)
                        .background(.white.opacity(0.09), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add files to shelf")
                .help("Choose files or folders")
            }

            Group {
                if store.urls.isEmpty {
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
                        LazyHStack(spacing: 6) {
                            ForEach(store.urls, id: \.self) { file in
                                ShelfFileTile(url: file, store: store)
                            }
                        }
                        .padding(.horizontal, 5)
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
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: store.targeted)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: store.urls)
    }
}

private struct ShelfFileTile: View {
    let url: URL
    let store: FileShelfStore
    @State private var thumbnail: NSImage?
    @State private var hovered = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        VStack(spacing: 4) {
            Group {
                if let thumbnail {
                    Image(nsImage: thumbnail).resizable().interpolation(.high).scaledToFit()
                } else {
                    Image(systemName: "doc").font(.title2)
                }
            }
            .frame(width: 50, height: 34)
            .clipShape(RoundedRectangle(cornerRadius: 3))

            Text(url.lastPathComponent)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .foregroundStyle(.white.opacity(0.90))
        .frame(width: 82, height: 63)
        .background(.white.opacity(hovered ? 0.12 : 0.055), in: RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .help("\(url.lastPathComponent)\nDrag to another app or folder")
        .onDrag { NSItemProvider(object: url as NSURL) }
        .contextMenu {
            Button("Show in Finder", systemImage: "magnifyingglass", action: reveal)
            Button("Remove from Shelf", systemImage: "minus.circle") { store.remove(url) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(url.lastPathComponent)
        .accessibilityAction(named: "Show in Finder", reveal)
        .accessibilityAction(named: "Remove from Shelf") { store.remove(url) }
        .task(id: url) { await loadThumbnail() }
    }

    private func reveal() { NSWorkspace.shared.activateFileViewerSelecting([url]) }

    private func loadThumbnail() async {
        if let cached = store.thumbnails.object(forKey: url as NSURL) {
            thumbnail = cached
            return
        }
        thumbnail = NSWorkspace.shared.icon(forFile: url.path)
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 50, height: 34),
                                                   scale: scale, representationTypes: .thumbnail)
        guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request),
              !Task.isCancelled else { return }
        let image = representation.nsImage
        store.thumbnails.setObject(image, forKey: url as NSURL)
        thumbnail = image
    }
}
