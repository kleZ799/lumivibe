import Foundation
import CoreBluetooth
import Core

/// Supervised one-tap colour test for the Cardi controller.
///
/// Safety rules enforced here:
/// - Only devices advertising FFF0 are listed.
/// - Only service FFE0 / characteristic FFE2 is discovered; nothing else is
///   even looked up, so nothing else can be written.
/// - FFE2 must report "write without response" or the test stays disabled.
/// - Only the four fixed `TestColour` packets can be sent (no arbitrary bytes),
///   at most one per 0.15 s.
/// - No notify subscription, no descriptor writes, no MTU requests, no
///   auto-reconnect. Disconnect frees the controller for Cardi Magic.
@MainActor
final class CardiColourTest: NSObject, ObservableObject {
    struct Candidate: Identifiable, Equatable {
        let id: UUID
        let name: String
        var rssi: Int
    }

    @Published private(set) var bluetoothState = "Not started"
    @Published private(set) var isScanning = false
    @Published private(set) var candidates: [Candidate] = []
    @Published private(set) var connectedName: String?
    @Published private(set) var status = ""
    @Published private(set) var isReady = false
    @Published private(set) var log: [String] = []

    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connected: CBPeripheral?
    private var colourCharacteristic: CBCharacteristic?
    private var lastWrite: TimeInterval = 0
    private var wantsScan = false

    private let advertisedService = CBUUID(string: CardiCandidate.advertisedService)
    private let serviceUUID = CBUUID(string: CardiCandidate.service)
    private let characteristicUUID = CBUUID(string: CardiCandidate.colourCharacteristic)

    func startScan() {
        wantsScan = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
            return
        }
        beginScan()
    }

    func stopScan() {
        wantsScan = false
        central?.stopScan()
        isScanning = false
    }

    private func beginScan() {
        guard wantsScan, let central, central.state == .poweredOn, !central.isScanning else { return }
        candidates = []
        central.scanForPeripherals(withServices: [advertisedService], options: nil)
        isScanning = true
        note("Scanning for controllers advertising FFF0…")
    }

    func connect(_ id: UUID) {
        guard let central, let p = peripherals[id] else { return }
        disconnect()
        stopScan()
        connected = p
        connectedName = p.name ?? "(no name)"
        status = "Connecting…"
        note("Connecting to \(connectedName!)")
        central.connect(p, options: nil)
    }

    /// Full disconnect; nothing reconnects afterwards.
    func disconnect() {
        if let p = connected { central?.cancelPeripheralConnection(p) }
        connected = nil
        colourCharacteristic = nil
        isReady = false
        if connectedName != nil { note("Disconnected") }
        connectedName = nil
        status = "Disconnected"
    }

    func send(_ colour: CardiCandidate.TestColour) {
        guard isReady, let p = connected, let c = colourCharacteristic,
              c.uuid == characteristicUUID, c.service?.uuid == serviceUUID else {
            note("Not sent: not connected to FFE0/FFE2")
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastWrite >= CardiCandidate.minWriteInterval else {
            note("Not sent: too fast, tap again")
            return
        }
        lastWrite = now
        let packet = colour.packet
        p.writeValue(packet, for: c, type: .withoutResponse)
        note("Sent \(colour.rawValue): \(packet.hexSpaced) → FFE2")
    }

    private func note(_ s: String) {
        log.insert("\(Date().formatted(date: .omitted, time: .standard))  \(s)", at: 0)
        if log.count > 50 { log.removeLast() }
    }
}

extension CardiColourTest: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        MainActor.assumeIsolated {
            switch state {
            case .poweredOn: bluetoothState = "On"
            case .poweredOff: bluetoothState = "Bluetooth is off"
            case .unauthorized: bluetoothState = "No permission — allow Bluetooth for Lumivibe in Settings"
            default: bluetoothState = "Not available"
            }
            if state != .poweredOn { isScanning = false; isReady = false }
            beginScan()
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? "(no name)"
        let id = peripheral.identifier
        let rssi = RSSI.intValue
        MainActor.assumeIsolated {
            peripherals[id] = peripheral
            if let i = candidates.firstIndex(where: { $0.id == id }) {
                candidates[i].rssi = rssi
            } else {
                candidates.append(Candidate(id: id, name: name, rssi: rssi))
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            guard peripheral == connected else { return }
            status = "Connected — looking for FFE0/FFE2…"
            peripheral.delegate = self
            peripheral.discoverServices([serviceUUID])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription ?? "unknown"
        MainActor.assumeIsolated {
            status = "Failed to connect: \(msg)"
            note(status)
            connected = nil
            connectedName = nil
            isReady = false
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription
        MainActor.assumeIsolated {
            guard peripheral == connected else { return }
            // No auto-reconnect.
            connected = nil
            colourCharacteristic = nil
            connectedName = nil
            isReady = false
            status = msg.map { "Disconnected: \($0)" } ?? "Disconnected"
            note(status)
        }
    }
}

extension CardiColourTest: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            guard let service = peripheral.services?.first(where: { $0.uuid == serviceUUID }) else {
                status = "This device has no FFE0 service — test disabled"
                note(status)
                return
            }
            peripheral.discoverCharacteristics([characteristicUUID], for: service)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            guard service.uuid == serviceUUID,
                  let c = service.characteristics?.first(where: { $0.uuid == characteristicUUID }) else {
                status = "FFE2 not found — test disabled"
                note(status)
                return
            }
            guard c.properties.contains(.writeWithoutResponse) else {
                status = "FFE2 is not write-without-response — test disabled"
                note(status)
                return
            }
            colourCharacteristic = c
            isReady = true
            status = "Ready — tap a colour and watch the lights"
            note("Ready on FFE0/FFE2")
        }
    }
}
