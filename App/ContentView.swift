import SwiftUI
import Core

/// Phase 1 placeholder: proves the app links against Core and runs.
/// It shows the 1 s colour fade between two demo colours — no Spotify, no BLE yet.
struct ContentView: View {
    @State private var smoother = ColorSmoother(initial: RGB(r8: 40, g8: 90, b8: 255))
    @State private var flip = false

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let c = smoother.color(at: t)
            VStack(spacing: 24) {
                Text("Lumivibe")
                    .font(.largeTitle.bold())
                RoundedRectangle(cornerRadius: 24)
                    .fill(Color(red: c.r, green: c.g, blue: c.b))
                    .frame(width: 200, height: 200)
                Button("Fade demo colour") {
                    flip.toggle()
                    let target = flip ? RGB(r8: 255, g8: 60, b8: 120) : RGB(r8: 40, g8: 90, b8: 255)
                    smoother.setTarget(target, at: Date().timeIntervalSinceReferenceDate)
                }
                .buttonStyle(.borderedProminent)
                Text("Core \(CoreInfo.version) · phase 1 shell")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
    }
}

#Preview { ContentView() }
