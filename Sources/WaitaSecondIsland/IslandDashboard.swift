import SwiftUI

extension IslandView {
    /// Everyday controls stay within one reach of playback. The full mixer is on Controls.
    func utilityRow() -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                SliderLine(symbol: model.muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                           value: model.muted ? 0 : model.volume, tint: .white,
                           tapSymbol: { model.actions.toggleMute() }) { model.actions.setVolume($0) }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 11))

            Button { model.tab = .shelf } label: {
                HStack(spacing: 7) {
                    Image(systemName: "tray")
                        .foregroundStyle(Color(red: 0.52, green: 0.87, blue: 0.76))
                    Text("File shelf")
                    if !model.fileShelf.urls.isEmpty {
                        Text("\(model.fileShelf.urls.count)").monospacedDigit().foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 11))
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 16)
    }
}

/// Original artwork for the preview record. It scales to both the tiny wing and the player sleeve.
struct DuskSleeve: View {
    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [Color(red: 0.22, green: 0.15, blue: 0.30),
                                  Color(red: 0.82, green: 0.40, blue: 0.34),
                                  Color(red: 0.99, green: 0.75, blue: 0.48)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width * 0.65, y: size.height)))
            let side = size.width
            let sun = CGRect(x: side * 0.48, y: side * 0.17, width: side * 0.32, height: side * 0.32)
            context.fill(Path(ellipseIn: sun), with: .color(Color(red: 1, green: 0.84, blue: 0.60)))
            for row in 0..<19 {
                let depth = Double(row) / 18
                var ridge = Path()
                for column in 0...68 {
                    let x = Double(column) / 68
                    let angle = (x * 1.48 + depth * 0.12) * .pi
                    let y = 0.38 + depth * 0.62 + 0.14 * sin(angle) + 0.055 * cos(angle * 2.4 + depth * 3)
                    let point = CGPoint(x: x * side, y: y * size.height)
                    if column == 0 { ridge.move(to: point) } else { ridge.addLine(to: point) }
                }
                ridge.addLine(to: CGPoint(x: side, y: size.height))
                ridge.addLine(to: CGPoint(x: 0, y: size.height))
                ridge.closeSubpath()
                context.fill(ridge, with: .color(Color(red: 0.30 - depth * 0.19, green: 0.18 - depth * 0.09, blue: 0.25 - depth * 0.09)))
                context.stroke(ridge, with: .color(.orange.opacity(0.5 - depth * 0.24)), lineWidth: side * 0.008)
            }
        }
        .accessibilityHidden(true)
    }
}
