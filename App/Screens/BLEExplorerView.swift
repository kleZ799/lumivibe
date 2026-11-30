import SwiftUI
import UIKit
import Core

/// Read-only Bluetooth explorer: find the Cardi controller and list what it offers.
struct BLEExplorerView: View {
    @EnvironmentObject private var explorer: BLEExplorer
    @State private var hideUnnamed = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Bluetooth", value: explorer.bluetoothState)
                    Button(explorer.isScanning ? "Stop scanning" : "Start scanning") {
                        explorer.isScanning ? explorer.stopScan() : explorer.startScan()
                    }
                    Toggle("Hide devices without a name", isOn: $hideUnnamed)
                } footer: {
                    Text("Read-only: this screen never sends anything to a device. Close Cardi Magic first — the controller accepts only one connection.")
                }

                Section {
                    NavigationLink("Cardi colour test") { CardiColourTestView() }
                } footer: {
                    Text("Sends one fixed colour per tap to the controller. Only use it in the car while watching the lights.")
                }

                Section("Nearby devices") {
                    let list = explorer.sortedDevices.filter { !hideUnnamed || $0.name != nil }
                    if list.isEmpty {
                        Text(explorer.isScanning ? "Looking…" : "Tap Start scanning.").foregroundStyle(.secondary)
                    }
                    ForEach(list) { device in
                        NavigationLink {
                            DeviceDetailView(deviceID: device.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(device.name ?? "(no name)").font(.headline)
                                    Spacer()
                                    Text("\(device.rssi) dBm").font(.caption).foregroundStyle(.secondary)
                                }
                                if !device.advertisement.isEmpty {
                                    Text(device.advertisement.joined(separator: "\n"))
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(3)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Bluetooth")
            .onDisappear { explorer.stopScan() }
        }
    }
}

struct DeviceDetailView: View {
    let deviceID: UUID
    @EnvironmentObject private var explorer: BLEExplorer
    @State private var copied = false

    private var isConnected: Bool { explorer.connectedID == deviceID }

    var body: some View {
        List {
            Section {
                Text(explorer.devices[deviceID]?.name ?? "(no name)").font(.headline)
                Text(deviceID.uuidString).font(.caption2.monospaced()).foregroundStyle(.secondary)
                if !explorer.connectionStatus.isEmpty {
                    Text(explorer.connectionStatus).font(.footnote)
                }
                if isConnected {
                    Button("Read all values (safe ones only)") { explorer.readAllSafe() }
                    Button("Disconnect", role: .destructive) { explorer.disconnect() }
                } else {
                    Button("Connect (read-only)") { explorer.connect(deviceID) }
                }
                Button(copied ? "Copied ✓" : "Copy report") {
                    UIPasteboard.general.string = explorer.report()
                    copied = true
                }
                ShareLink("Share report", item: explorer.report())
            } footer: {
                Text("Copy the report and paste it to Claude. ⚠️ marks firmware-update parts that the app will never touch.")
            }

            if isConnected {
                ForEach(explorer.services) { service in
                    Section {
                        ForEach(service.characteristics) { c in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(c.uuid).font(.caption.monospaced().bold())
                                Text(c.properties.joined(separator: " · "))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                if case .firmwareUpdate(let why) = c.risk {
                                    Text("⚠️ \(why) — not touched").font(.caption2).foregroundStyle(.orange)
                                } else if c.isReadable && !service.risk.isDangerous {
                                    Button("Read") { explorer.read(c) }
                                        .font(.caption)
                                        .buttonStyle(.bordered)
                                }
                                if let v = c.value {
                                    Text("\(v.hexSpaced)\n\"\(v.asciiPreview)\"")
                                        .font(.caption2.monospaced())
                                        .textSelection(.enabled)
                                }
                                if let e = c.error {
                                    Text(e).font(.caption2).foregroundStyle(.red)
                                }
                            }
                        }
                    } header: {
                        if case .firmwareUpdate(let why) = service.risk {
                            Text("Service \(service.id) ⚠️ \(why)")
                        } else {
                            Text("Service \(service.id)")
                        }
                    }
                }
            }

            Section("Log") {
                ForEach(Array(explorer.log.prefix(20).enumerated()), id: \.offset) { _, line in
                    Text(line).font(.caption2.monospaced())
                }
            }
        }
        .navigationTitle("Device")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { if isConnected { explorer.disconnect() } }
    }
}
