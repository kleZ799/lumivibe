import SwiftUI
import Core

/// Preview of the colour the lights will get, fading over ~1 s like the
/// real lights will, plus the palette clusters it was chosen from.
struct SwatchView: View {
    let extraction: ColorExtraction?

    @State private var smoother = ColorSmoother(initial: .black, duration: 1.0)

    var body: some View {
        VStack(spacing: 10) {
            TimelineView(.animation) { context in
                let c = smoother.color(at: context.date.timeIntervalSinceReferenceDate)
                RoundedRectangle(cornerRadius: 16)
                    .fill(c.swiftUI)
                    .frame(height: 72)
                    .overlay(
                        Text(label)
                            .font(.caption.monospaced().bold())
                            .padding(6)
                            .background(.ultraThinMaterial, in: Capsule()),
                        alignment: .bottomTrailing)
                    .shadow(color: c.swiftUI.opacity(0.6), radius: 18)
            }

            if let palette = extraction?.palette, !palette.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(palette.enumerated()), id: \.offset) { index, swatch in
                        VStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(swatch.color.swiftUI)
                                .frame(height: 24)
                                .overlay(RoundedRectangle(cornerRadius: 6)
                                    .stroke(index == 0 ? Color.primary : .clear, lineWidth: 2))
                            Text("\(Int((swatch.population * 100).rounded()))%")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .onAppear { retarget() }
        .onChange(of: extraction) { _, _ in retarget() }
    }

    private var label: String {
        guard let extraction else { return "—" }
        if extraction.isFallback { return "lights off (black & white cover)" }
        return extraction.isMuted ? "\(extraction.color.hex) · faded cover, boosted" : extraction.color.hex
    }

    private func retarget() {
        let target = extraction?.color ?? .black
        smoother.setTarget(target, at: Date().timeIntervalSinceReferenceDate)
    }
}

extension RGB {
    var swiftUI: Color { Color(.sRGB, red: r, green: g, blue: b) }
}
