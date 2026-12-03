import AppKit
import SwiftUI

struct ClipboardView: View {
    private enum Page { case recent, all, settings }

    @Bindable var history: IslandClipboard
    @Environment(\.islandReduceMotion) private var reduceMotion
    @State private var page: Page = .recent
    @State private var interaction = 0
    @State private var confirmsClearAll = false

    private var displayedEntries: [IslandClipboard.Entry] {
        page == .all ? history.entries : Array(history.entries.prefix(history.visibleCount))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if page == .settings {
                settings
            } else if confirmsClearAll {
                HStack {
                    Text("Clear all clips and pins?").font(.system(size: 13, weight: .medium))
                    Spacer()
                    Button("Cancel") { confirmsClearAll = false }
                    Button("Clear All", role: .destructive) {
                        history.clear(keepingPins: false)
                        confirmsClearAll = false
                    }
                }
                .controlSize(.small)
                .frame(maxHeight: .infinity)
            } else if displayedEntries.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(history.monitoring ? "No clips yet" : "Clipboard monitoring is off")
                        .font(.system(size: 13, weight: .semibold))
                    if history.monitoring {
                        Text("Copy text, a link, an image, or a file to add it here.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Button("Turn on monitoring") { history.monitoring = true }
                            .controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                clips
            }
            if page != .settings, let message = history.message {
                Text(message).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 6)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .task(id: CollapseSession(seconds: history.autoCollapse && page != .settings && !confirmsClearAll
                                  ? history.collapseSeconds : nil,
                                  interaction: interaction)) {
            guard history.autoCollapse, page != .settings, !confirmsClearAll else { return }
            do {
                try await Task.sleep(for: .seconds(history.collapseSeconds))
                history.closePanel()
            } catch { } // The view closed or the countdown restarted.
        }
    }

    private struct CollapseSession: Equatable {
        var seconds: Int?
        var interaction: Int
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(page == .settings ? "Clipboard Settings" : "Clipboard")
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            if page == .settings {
                Button("Done") { show(.recent) }.controlSize(.small)
            } else {
                if page == .all || history.entries.count > history.visibleCount {
                    Button(page == .all ? "Recent" : "All Clips") { show(page == .all ? .recent : .all) }
                        .controlSize(.small)
                }
                if !history.entries.isEmpty { historyActions }
                Button { show(.settings) } label: {
                    Image(systemName: "gearshape").frame(width: 28, height: 26)
                }
                .buttonStyle(.plain)
                .help("Clipboard Settings")
                .accessibilityLabel("Clipboard Settings")
                Button(action: history.closePanel) {
                    Image(systemName: "xmark").frame(width: 28, height: 26)
                }
                .buttonStyle(.plain)
                .help("Hide Clipboard")
                .accessibilityLabel("Hide Clipboard")
            }
        }
        .frame(height: 32)
    }

    private var historyActions: some View {
        Menu {
            Button("Clear Unpinned", role: .destructive) {
                interaction += 1
                history.clear(keepingPins: true)
            }
            Button("Clear All Clips", role: .destructive) {
                interaction += 1
                confirmsClearAll = true
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Clear clipboard history")
        .accessibilityLabel("Clear clipboard history")
    }

    private var clips: some View {
        GeometryReader { size in
            let count = max(displayedEntries.count, 1)
            let recentWidth = (size.size.width - CGFloat(count - 1) * 8) / CGFloat(count)
            if page == .all || recentWidth < 78 {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 8) {
                        cards(width: page == .all ? 128 : 80)
                    }
                    .padding(.top, 2)
                }
                .scrollIndicators(.visible)
            } else {
                HStack(alignment: .top, spacing: 8) {
                    cards(width: min(152, recentWidth))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
            }
        }
        .frame(height: 108)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: displayedEntries.map(\.id))
    }

    private func cards(width: CGFloat) -> some View {
        ForEach(displayedEntries) { entry in
            HangingClipCard(entry: entry, history: history) { interaction += 1 }
                .frame(width: width)
                .transition(reduceMotion ? .opacity : .offset(y: -5).combined(with: .opacity))
        }
    }

    private var settings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Monitor clipboard", isOn: $history.monitoring)
                        Toggle("Include screenshots", isOn: $history.includesScreenshots)
                            .disabled(!history.monitoring)
                        Toggle("Keep pins after quitting", isOn: Binding(get: { history.persistsPins },
                                                                         set: history.setPersistsPins))
                        Toggle("Hide automatically", isOn: $history.autoCollapse)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        Picker("Visible clips", selection: $history.visibleCount) {
                            ForEach(IslandClipboard.visibleCounts, id: \.self) { Text("\($0)").tag($0) }
                        }
                        Picker("History limit", selection: $history.historyLimit) {
                            ForEach(IslandClipboard.historyLimits, id: \.self) {
                                Text("\($0)").tag($0).disabled($0 < history.pinnedCount)
                            }
                        }
                        Picker("Hide after", selection: $history.collapseSeconds) {
                            ForEach(IslandClipboard.collapseDurations, id: \.self) { Text("\($0) sec").tag($0) }
                        }
                        .disabled(!history.autoCollapse)
                        Picker("Shortcut", selection: $history.shortcut) {
                            ForEach(ClipboardShortcut.Choice.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    .frame(maxWidth: 218, alignment: .leading)
                    .pickerStyle(.menu)
                }
                if history.shortcutUnavailable {
                    Text("This shortcut is unavailable. Choose another or open Clipboard from the menu bar.")
                        .foregroundStyle(.secondary)
                }
                if let message = history.message {
                    Text(message).foregroundStyle(.secondary)
                }
            }
            .font(.caption)
            .controlSize(.small)
            .toggleStyle(.checkbox)
        }
    }

    private func show(_ target: Page) {
        interaction += 1
        confirmsClearAll = false
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { page = target }
    }
}

struct HangingClipCard: View {
    nonisolated static let cardHeight: CGFloat = 92
    let entry: IslandClipboard.Entry
    let history: IslandClipboard
    var drop: CGFloat? = nil
    var paste: (() -> Void)? = nil
    let touched: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let drop {
                VStack(spacing: -1) {
                    Circle().strokeBorder(.white.opacity(0.44), lineWidth: 1.5).frame(width: 7, height: 7)
                    Capsule().fill(.white.opacity(0.25)).frame(width: 2, height: drop)
                    Capsule().fill(.white.opacity(0.45)).frame(width: 18, height: 5)
                }.accessibilityHidden(true)
            }
            HStack(spacing: 0) {
                copyControl
                Menu {
                    Button("Copy", action: copy)
                    Button(entry.pinned ? "Unpin" : "Pin") { touched(); history.togglePin(entry) }
                    Button("Remove", role: .destructive) { touched(); history.remove(entry) }
                } label: {
                    Image(systemName: entry.pinned ? "pin.fill" : "ellipsis")
                        .font(.system(size: 10, weight: .semibold))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(entry.pinned ? "Pinned clip actions" : "Clip actions")
                .accessibilityLabel(entry.pinned ? "Pinned clip actions" : "Clip actions")
                .padding(.trailing, 4)
            }
            .frame(height: Self.cardHeight)
            .background(cardColor, in: RoundedRectangle(cornerRadius: 13))
            .overlay {
                RoundedRectangle(cornerRadius: 13)
                    .strokeBorder(.white.opacity(0.07), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }

    private var cardColor: Color {
        if drop != nil { return Color(white: entry.pinned ? 0.16 : 0.115) }
        return .white.opacity(entry.pinned ? 0.15 : 0.085)
    }

    @ViewBuilder
    private var copyControl: some View {
        let button = Button(action: paste ?? copy) {
            VStack(alignment: .leading, spacing: 4) {
                preview
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
                    .truncationMode(drop == nil ? .middle : .tail)
                Text(entry.date, format: .dateTime.hour().minute())
                    .font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.vertical, 4)
            .padding(.leading, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(paste == nil ? "Copy to clipboard" : "Click to paste or drag to a field.")
        .accessibilityLabel(paste == nil ? "Copy \(title)" : "Paste \(title)")
        if canDrag {
            button.onDrag {
                touched()
                return history.dragProvider(for: entry) ?? NSItemProvider()
            }
        } else {
            button
        }
    }

    private var canDrag: Bool {
        switch entry.payload {
        case .files(let urls): urls.count == 1
        case .screenshot(let url): FileManager.default.fileExists(atPath: url.path)
        default: true
        }
    }

    @ViewBuilder
    private var preview: some View {
        if case .image(let data, _) = entry.payload, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().scaledToFit().frame(width: 25, height: 15)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .accessibilityHidden(true)
        } else {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(height: 15)
                .accessibilityHidden(true)
        }
    }

    private var symbol: String {
        switch entry.payload {
        case .text: "text.alignleft"
        case .link: "link"
        case .image: "photo"
        case .files: "doc"
        case .screenshot: "camera.viewfinder"
        }
    }

    private var title: String {
        switch entry.payload {
        case .text(let text):
            String(text.prefix(160)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        case .link(let url):
            (url.host ?? "Link") + (url.path == "/" ? "" : url.path)
        case .image:
            "Copied image"
        case .files(let urls):
            urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) files"
        case .screenshot(let url):
            url.lastPathComponent
        }
    }

    private func copy() {
        touched()
        history.copy(entry)
    }
}
