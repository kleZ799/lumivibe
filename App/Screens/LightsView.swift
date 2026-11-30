import SwiftUI
import Core

struct LightsView: View {
    @EnvironmentObject private var pipeline: LightPipeline
    @EnvironmentObject private var mock: MockController
    @EnvironmentObject private var cardi: CardiBLEController
    @EnvironmentObject private var coordinator: SyncCoordinator
    @EnvironmentObject private var keepAlive: KeepAlive

    private var syncing: Bool { coordinator.mode == .sync }

    var body: some View {
        NavigationStack {
            List {
                modeSection
                controllerSection
                sendingSection
                if !syncing { mockSection }
            }
            .navigationTitle("Lights")
        }
    }

    // MARK: Mode

    private var modeSection: some View {
        Section {
            HStack(spacing: 12) {
                Button {
                    coordinator.startSync()
                } label: {
                    Label("Sync", systemImage: "waveform")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(syncing ? .green : .gray)

                Button {
                    coordinator.handoff()
                } label: {
                    Label("Handoff", systemImage: "hand.raised")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(syncing ? .gray : .orange)
            }
            .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
        } header: {
            Text(syncing ? "Mode: Sync" : "Mode: Handoff")
        } footer: {
            if syncing {
                Text("Car lights follow the music, also with the phone locked. Spotify keeps playing normally.\(keepAlive.lastError.map { "\nBackground audio problem: \($0)" } ?? "")")
            } else {
                Text("Lumivibe is fully disconnected and won't reconnect — open Cardi Magic to use the lights.")
            }
        }
    }

    // MARK: Controller

    private var controllerSection: some View {
        Section {
            LabeledContent("Status", value: cardi.status)
            if let name = cardi.connectedName {
                LabeledContent("Controller", value: name)
            }
            if !syncing {
                Button(cardi.isScanning ? "Stop scanning" : "Find controller") {
                    cardi.isScanning ? cardi.stopScan() : cardi.startScan()
                }
                ForEach(cardi.candidates.sorted { $0.rssi > $1.rssi }) { c in
                    Button {
                        cardi.stopScan()
                        // Remember it, then start syncing with it.
                        cardi.connect(c.id)
                        coordinator.startSync()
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
            Text(syncing
                 ? "If the car is off or out of range, Lumivibe waits and reconnects by itself."
                 : "First time: close Cardi Magic, tap Find controller, then tap ATW-FWD-A554.")
        }
    }

    // MARK: Now sending

    private var sendingSection: some View {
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
    }

    // MARK: Mock (testing without the car)

    private var mockSection: some View {
        Section {
            Toggle("Run with mock lights", isOn: Binding(
                get: { pipeline.isRunning && pipeline.controller === mock },
                set: { on in
                    pipeline.use(mock)
                    on ? pipeline.start() : pipeline.stop()
                }))
            ForEach(mock.recent.prefix(10)) { entry in
                HStack {
                    Circle().fill(entry.color.swiftUI).frame(width: 14, height: 14)
                    Text(entry.packet.hexSpaced).font(.caption.monospaced())
                }
            }
        } header: {
            Text("Test without the car")
        } footer: {
            Text("Mock sends nothing over Bluetooth. Only available in Handoff mode.")
        }
    }

    static func describe(_ packet: Data) -> String {
        if packet.first == 0x3C { return String(decoding: packet, as: UTF8.self) }
        return packet.hexSpaced
    }
}
