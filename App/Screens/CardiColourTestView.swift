import SwiftUI
import Core

struct CardiColourTestView: View {
    @StateObject private var test = CardiColourTest()
    @State private var confirmed = false

    var body: some View {
        List {
            Section {
                Text("This sends ONE short colour message per tap, only to FFE2 on the controller. It uses a message format published for Cardi K3/K4 kits that has not been confirmed on your K6 yet.")
                    .font(.footnote)
                Toggle("Cardi Magic is closed and I'm watching the lights", isOn: $confirmed)
            } header: {
                Text("Before you start")
            } footer: {
                Text("If the lights get stuck, switch the car (or the kit) off and on, then use Cardi Magic.")
            }

            if confirmed {
                Section("1. Find the controller") {
                    LabeledContent("Bluetooth", value: test.bluetoothState)
                    Button(test.isScanning ? "Stop scanning" : "Scan") {
                        test.isScanning ? test.stopScan() : test.startScan()
                    }
                    ForEach(test.candidates.sorted { $0.rssi > $1.rssi }) { c in
                        Button {
                            test.connect(c.id)
                        } label: {
                            HStack {
                                Text(c.name)
                                Spacer()
                                Text("\(c.rssi) dBm").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("2. Send a test colour") {
                    if let name = test.connectedName {
                        LabeledContent("Connected to", value: name)
                    }
                    Text(test.status.isEmpty ? "Not connected" : test.status).font(.footnote)
                    HStack(spacing: 10) {
                        ForEach(CardiCandidate.TestColour.allCases, id: \.self) { colour in
                            Button(colour.rawValue.capitalized) { test.send(colour) }
                                .buttonStyle(.borderedProminent)
                                .tint(colour == .off ? .gray : colour.rgb.swiftUI)
                                .disabled(!test.isReady)
                        }
                    }
                    if test.connectedName != nil {
                        Button("Disconnect (lets Cardi Magic connect)", role: .destructive) { test.disconnect() }
                    }
                }

                Section("Log") {
                    ForEach(Array(test.log.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.caption2.monospaced())
                    }
                }
            }
        }
        .navigationTitle("Colour test")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            test.stopScan()
            test.disconnect()
        }
    }
}
