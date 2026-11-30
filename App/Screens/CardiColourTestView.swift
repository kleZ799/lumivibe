import SwiftUI
import Core

/// One fixed colour per tap, using the format captured from Cardi Magic.
struct CardiColourTestView: View {
    @EnvironmentObject private var cardi: CardiBLEController
    @EnvironmentObject private var pipeline: LightPipeline
    @EnvironmentObject private var coordinator: SyncCoordinator

    var body: some View {
        List {
            Section {
                Text("Each tap sends one colour command (e.g. <06ff0000>) to FFE2 — the same message Cardi Magic sends. Close Cardi Magic first.")
                    .font(.footnote)
                LabeledContent("Status", value: cardi.status)
                if cardi.connectedName == nil {
                    Button("Connect to saved controller") { cardi.connectSaved() }
                    Button(cardi.isScanning ? "Stop scanning" : "Find controller") {
                        cardi.isScanning ? cardi.stopScan() : cardi.startScan()
                    }
                    ForEach(cardi.candidates.sorted { $0.rssi > $1.rssi }) { c in
                        Button("\(c.name)  (\(c.rssi) dBm)") { cardi.connect(c.id) }
                    }
                } else {
                    Button("Disconnect (lets Cardi Magic connect)", role: .destructive) { cardi.disconnect() }
                }
            }

            Section("Tap a colour, watch the lights") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))], spacing: 8) {
                    ForEach(CardiProtocol.TestColour.allCases, id: \.self) { colour in
                        Button(colour.rawValue.capitalized) { cardi.sendTest(colour) }
                            .buttonStyle(.borderedProminent)
                            .tint(colour == .black ? .gray : colour.rgb.swiftUI)
                            .disabled(!cardi.isReady)
                    }
                }
            }

            Section("Log") {
                ForEach(Array(cardi.log.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.caption2.monospaced())
                }
            }
        }
        .navigationTitle("Colour test")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { pipeline.stop() } // avoid music sync overwriting test colours
        .onDisappear { if coordinator.mode == .sync { pipeline.start() } }
    }
}
