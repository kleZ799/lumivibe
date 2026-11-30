import SwiftUI
import Core

struct LightsView: View {
    @EnvironmentObject private var pipeline: LightPipeline
    @EnvironmentObject private var mock: MockController
    @EnvironmentObject private var cardi: CardiBLEController

    private var usingCardi: Bool { pipeline.controller === cardi }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Lights", selection: Binding(
                        get: { usingCardi },
                        set: { pipeline.use($0 ? cardi : mock) })) {
                        Text("Mock").tag(false)
                        Text("Car lights").tag(true)
                    }
                    .pickerStyle(.segmented)

                    Toggle("Sync with music", isOn: Binding(
                        get: { pipeline.isRunning },
                        set: { $0 ? pipeline.start() : pipeline.stop() }))
                        .disabled(usingCardi && !cardi.isReady)
                } footer: {
                    Text(usingCardi
                         ? "Keep Lumivibe open while syncing for now. Background syncing comes in the next phase."
                         : "Mock sends nothing over Bluetooth; it shows what would be sent.")
                }

                if usingCardi {
                    cardiSection
                }

                Section("Now sending") {
                    HStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill((pipeline.lastColor ?? .black).swiftUI)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading) {
                            Text(pipeline.lastColor?.hex ?? "—").font(.body.monospaced())
                            Text("packet: \(pipeline.lastPacket.map(Self.describe) ?? "—")")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    LabeledContent("Writes in last second", value: "\(pipeline.writesLastSecond) (max 10)")
                    LabeledContent("Total writes", value: "\(pipeline.totalWrites)")
                }

                if !usingCardi {
                    Section("Recent mock writes") {
                        if mock.recent.isEmpty {
                            Text("None yet. Turn on Sync and play a song.").foregroundStyle(.secondary)
                        }
                        ForEach(mock.recent) { entry in
                            HStack {
                                Circle().fill(entry.color.swiftUI).frame(width: 14, height: 14)
                                Text(entry.packet.hexSpaced).font(.caption.monospaced())
                            }
                        }
                    }
                }
            }
            .navigationTitle("Lights")
        }
    }

    private var cardiSection: some View {
        Section {
            LabeledContent("Bluetooth", value: cardi.bluetoothState)
            LabeledContent("Status", value: cardi.status)
            if let name = cardi.connectedName {
                LabeledContent("Controller", value: name)
                Button("Disconnect (lets Cardi Magic connect)", role: .destructive) {
                    pipeline.stop()
                    cardi.disconnect()
                }
            } else {
                Button("Connect to saved controller") { cardi.connectSaved() }
                Button(cardi.isScanning ? "Stop scanning" : "Find controller") {
                    cardi.isScanning ? cardi.stopScan() : cardi.startScan()
                }
                ForEach(cardi.candidates.sorted { $0.rssi > $1.rssi }) { c in
                    Button {
                        cardi.connect(c.id)
                    } label: {
                        HStack {
                            Text(c.name)
                            Spacer()
                            Text("\(c.rssi) dBm").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if cardi.dropped > 0 {
                LabeledContent("Skipped (Bluetooth busy)", value: "\(cardi.dropped)")
            }
        } header: {
            Text("Car lights")
        } footer: {
            Text("Close Cardi Magic first — the controller accepts one app at a time. Lumivibe only sends colour commands, exactly like Cardi Magic does.")
        }
    }

    static func describe(_ packet: Data) -> String {
        if packet.first == 0x3C { return String(decoding: packet, as: UTF8.self) }
        return packet.hexSpaced
    }
}
