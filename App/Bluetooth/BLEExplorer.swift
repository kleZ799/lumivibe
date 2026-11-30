import Foundation
import CoreBluetooth
import Core

/// READ-ONLY Bluetooth explorer: scan, connect, list services/characteristics,
/// read values. This type intentionally contains **no write calls** of any kind
/// (no writeValue, no setNotifyValue, no descriptor writes).
/// Characteristics flagged by `BLESafety` (firmware/OTA/DFU) are not even read.
@MainActor
final class BLEExplorer: NSObject, ObservableObject {
    struct Device: Identifiable, Equatable {
        let id: UUID
        var name: String?
        var rssi: Int
        var advertisement: [String]
        var connectable: Bool?
    }

    struct CharacteristicInfo: Identifiable, Equatable {
        let id: String           // service/characteristic
        let uuid: String
        let properties: [String]
        let risk: BLESafety.Risk
        var value: Data?
        var error: String?
        var isReadable: Bool { properties.contains("read") }
    }

    struct ServiceInfo: Identifiable, Equatable {
        let id: String
        let isPrimary: Bool
        let risk: BLESafety.Risk
        var characteristics: [CharacteristicInfo]
    }

    @Published private(set) var bluetoothState = "Not started"
    @Published private(set) var isScanning = false
    @Published private(set) var devices: [UUID: Device] = [:]
    @Published private(set) var connectedID: UUID?
    @Published private(set) var connectionStatus = ""
    @Published private(set) var services: [ServiceInfo] = []
    @Published private(set) var log: [String] = []

    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var characteristics: [String: CBCharacteristic] = [:]
    private var wantsScan = false
    private var lastConnectedID: UUID?

    var sortedDevices: [Device] {
        devices.values.sorted {
            if ($0.name == nil) != ($1.name == nil) { return $0.name != nil }
            return $0.rssi > $1.rssi
        }
    }

    // MARK: Scanning

    /// Creates the central lazily so the Bluetooth permission prompt only
    /// appears when the user opens the explorer.
    func startScan() {
        wantsScan = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
            return // scanning starts once state is .poweredOn
        }
        beginScanIfPossible()
    }

    func stopScan() {
        wantsScan = false
        central?.stopScan()
        isScanning = false
    }

    func clearDevices() {
        devices = devices.filter { $0.key == connectedID }
    }

    private func beginScanIfPossible() {
        guard wantsScan, let central, central.state == .poweredOn, !central.isScanning else { return }
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        isScanning = true
        note("Scanning…")
    }

    // MARK: Connecting (read-only)

    func connect(_ id: UUID) {
        guard let central, let p = peripherals[id] else { return }
        disconnect()
        stopScan()
        services = []
        characteristics = [:]
        connectedID = id
        lastConnectedID = id
        connectionStatus = "Connecting…"
        note("Connecting to \(p.name ?? id.uuidString)")
        central.connect(p, options: nil)
    }

    /// Fully disconnects (frees the controller for Cardi Magic).
    func disconnect() {
        guard let id = connectedID else { return }
        if let p = peripherals[id] { central?.cancelPeripheralConnection(p) }
        connectedID = nil
        connectionStatus = "Disconnected"
        note("Disconnected")
    }

    func read(_ info: CharacteristicInfo) {
        guard !info.risk.isDangerous, info.isReadable,
              let id = connectedID, let p = peripherals[id],
              let c = characteristics[info.id] else { return }
        p.readValue(for: c)
    }

    func readAllSafe() {
        for s in services where !s.risk.isDangerous {
            for c in s.characteristics where c.isReadable && !c.risk.isDangerous { read(c) }
        }
    }

    // MARK: Report

    /// Plain-text report to paste into a chat.
    func report() -> String {
        var lines = ["Lumivibe BLE Explorer report", "Date: \(Date().formatted())", ""]
        if let id = connectedID ?? lastConnectedID, let d = devices[id] {
            lines.append("Device: \(d.name ?? "(no name)")\(connectedID == nil ? " (disconnected now)" : "")")
            lines.append("iOS id: \(id.uuidString)")
            lines.append("RSSI: \(d.rssi)")
            lines += d.advertisement.map { "Adv: \($0)" }
        } else {
            lines.append("Not connected. Nearby devices:")
            for d in sortedDevices.prefix(20) {
                lines.append("- \(d.name ?? "(no name)") rssi \(d.rssi) \(d.advertisement.joined(separator: "; "))")
            }
        }
        for s in services {
            lines.append("")
            lines.append("Service \(s.id)\(s.isPrimary ? "" : " (secondary)")\(riskText(s.risk))")
            for c in s.characteristics {
                var line = "  Char \(c.uuid) [\(c.properties.joined(separator: ","))]\(riskText(c.risk))"
                if let v = c.value { line += " value: \(v.hexSpaced) \"\(v.asciiPreview)\"" }
                if let e = c.error { line += " error: \(e)" }
                lines.append(line)
            }
        }
        return lines.joined(separator: "\n")
    }

    private func riskText(_ r: BLESafety.Risk) -> String {
        if case .firmwareUpdate(let why) = r { return "  ⚠️ FIRMWARE/OTA (\(why)) — never touched" }
        return ""
    }

    private func note(_ s: String) {
        log.insert("\(Date().formatted(date: .omitted, time: .standard))  \(s)", at: 0)
        if log.count > 100 { log.removeLast() }
    }

    static func propertyNames(_ p: CBCharacteristicProperties) -> [String] {
        var out: [String] = []
        if p.contains(.broadcast) { out.append("broadcast") }
        if p.contains(.read) { out.append("read") }
        if p.contains(.writeWithoutResponse) { out.append("writeNoResp") }
        if p.contains(.write) { out.append("write") }
        if p.contains(.notify) { out.append("notify") }
        if p.contains(.indicate) { out.append("indicate") }
        if p.contains(.authenticatedSignedWrites) { out.append("signedWrite") }
        if p.contains(.extendedProperties) { out.append("extended") }
        return out
    }
}

// MARK: - CBCentralManagerDelegate

extension BLEExplorer: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        MainActor.assumeIsolated {
            switch state {
            case .poweredOn: bluetoothState = "On"
            case .poweredOff: bluetoothState = "Bluetooth is off"
            case .unauthorized: bluetoothState = "No permission — allow Bluetooth for Lumivibe in Settings"
            case .unsupported: bluetoothState = "Not supported"
            case .resetting: bluetoothState = "Resetting"
            default: bluetoothState = "Unknown"
            }
            if state != .poweredOn { isScanning = false }
            beginScanIfPossible()
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        var adv: [String] = []
        if let local = advertisementData[CBAdvertisementDataLocalNameKey] as? String { adv.append("localName=\(local)") }
        if let uuids = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID], !uuids.isEmpty {
            adv.append("services=\(uuids.map(\.uuidString).joined(separator: ","))")
        }
        if let m = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data { adv.append("mfr=\(m.hexSpaced)") }
        if let sd = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
            for (k, v) in sd { adv.append("serviceData[\(k.uuidString)]=\(v.hexSpaced)") }
        }
        let connectable = (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue
        let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let id = peripheral.identifier
        let rssi = RSSI.intValue
        MainActor.assumeIsolated {
            peripherals[id] = peripheral
            devices[id] = Device(id: id, name: name, rssi: rssi, advertisement: adv, connectable: connectable)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            connectionStatus = "Connected — discovering services…"
            note("Connected")
            peripheral.delegate = self
            peripheral.discoverServices(nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription ?? "unknown"
        MainActor.assumeIsolated {
            connectedID = nil
            connectionStatus = "Failed to connect: \(msg)"
            note("Connect failed: \(msg)")
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier
        let msg = error?.localizedDescription
        MainActor.assumeIsolated {
            // No auto-reconnect in the explorer, ever.
            if connectedID == id { connectedID = nil }
            connectionStatus = msg.map { "Disconnected: \($0)" } ?? "Disconnected"
            note(connectionStatus)
        }
    }
}

// MARK: - CBPeripheralDelegate (discovery + reads only)

extension BLEExplorer: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            if let error { note("Service discovery error: \(error.localizedDescription)") }
            let found = peripheral.services ?? []
            services = found.map {
                ServiceInfo(id: $0.uuid.uuidString, isPrimary: $0.isPrimary,
                            risk: BLESafety.risk(service: $0.uuid.uuidString), characteristics: [])
            }
            connectionStatus = "Connected — \(found.count) services"
            for s in found { peripheral.discoverCharacteristics(nil, for: s) }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            let sid = service.uuid.uuidString
            guard let index = services.firstIndex(where: { $0.id == sid }) else { return }
            services[index].characteristics = (service.characteristics ?? []).map { c in
                let key = "\(sid)/\(c.uuid.uuidString)"
                characteristics[key] = c
                return CharacteristicInfo(id: key, uuid: c.uuid.uuidString,
                                          properties: Self.propertyNames(c.properties),
                                          risk: BLESafety.risk(service: sid, characteristic: c.uuid.uuidString))
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let sid = characteristic.service?.uuid.uuidString ?? "?"
        let key = "\(sid)/\(characteristic.uuid.uuidString)"
        let value = characteristic.value
        let msg = error?.localizedDescription
        MainActor.assumeIsolated {
            for s in services.indices {
                if let c = services[s].characteristics.firstIndex(where: { $0.id == key }) {
                    services[s].characteristics[c].value = value
                    services[s].characteristics[c].error = msg
                }
            }
        }
    }
}
