import SwiftUI
import Core

/// Phase 4: drives the MockController so the full colour pipeline
/// (fade → encode → ≤10 writes/s, changes only) can be checked on the phone.
struct LightsView: View {
    @EnvironmentObject private var pipeline: LightPipeline
    @EnvironmentObject private var mock: MockController

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Sync (mock lights)", isOn: Binding(
                        get: { pipeline.isRunning },
                        set: { $0 ? pipeline.start() : pipeline.stop() }))
                    LabeledContent("Controller", value: pipeline.controller.displayName)
                } footer: {
                    Text("No Bluetooth is used here. This shows exactly what would be sent to the lights. The real Cardi controller is added in phase 5, after its packet format is known.")
                }

                Section("Now sending") {
                    HStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill((pipeline.lastColor ?? .black).swiftUI)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading) {
                            Text(pipeline.lastColor?.hex ?? "—").font(.body.monospaced())
                            Text("packet: \(pipeline.lastPacket?.hexSpaced ?? "—")")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    LabeledContent("Writes in last second", value: "\(pipeline.writesLastSecond) (max 10)")
                    LabeledContent("Total writes", value: "\(pipeline.totalWrites)")
                }

                Section("Recent writes") {
                    if mock.recent.isEmpty {
                        Text("None yet. Turn on Sync and play a song.").foregroundStyle(.secondary)
                    }
                    ForEach(mock.recent) { entry in
                        HStack {
                            Circle().fill(entry.color.swiftUI).frame(width: 14, height: 14)
                            Text(entry.packet.hexSpaced).font(.caption.monospaced())
                            Spacer()
                            Text(entry.time.formatted(.dateTime.hour().minute().second()))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Lights")
        }
    }
}
