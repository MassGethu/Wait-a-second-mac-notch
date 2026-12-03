import IslandCore
import SwiftUI

struct CompactLyricsPreview: View {
    let document: LyricDocument
    let active: Int?
    let accent: Color
    @Environment(\.islandReduceMotion) private var reduceMotion

    static let lineHeight: CGFloat = 21
    static let verticalPadding: CGFloat = 4
    static let gap: CGFloat = 8
    static let topInset: CGFloat = 3

    static func width(pillWidth: CGFloat, maximumWidth: CGFloat) -> CGFloat {
        min(220, (maximumWidth - pillWidth) / 2 - 12)
    }

    static var height: CGFloat { lineHeight * 3 + verticalPadding * 2 }

    var body: some View {
        let start = min(max(0, (active ?? 0) - 1), max(0, document.lines.count - 3))
        let visibleLines = start..<min(start + 3, document.lines.count)
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(document.lines.indices, id: \.self) { index in
                        let line = document.lines[index].text
                        let current = index == active && !line.isEmpty
                        HStack(spacing: 7) {
                            Circle().fill(accent)
                                .frame(width: 4, height: 4)
                                .opacity(current ? 1 : 0)
                            Text(line.isEmpty ? " " : line)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white.opacity(current ? 1 : index < (active ?? 0) ? 0.36 : 0.57))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: Self.lineHeight, maxHeight: Self.lineHeight, alignment: .leading)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.26), value: current)
                        .id(index)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: Self.lineHeight * 3)
            .onChange(of: start, initial: true) { previous, next in
                withAnimation(reduceMotion || previous == next ? nil : .smooth(duration: 0.48)) {
                    proxy.scrollTo(next, anchor: .top)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, Self.verticalPadding)
        .background {
            RoundedRectangle(cornerRadius: 11)
                .fill(.black.opacity(0.92))
                .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(accent.opacity(0.16)) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(visibleLines.map { document.lines[$0].text }.joined(separator: "\n"))
    }
}
