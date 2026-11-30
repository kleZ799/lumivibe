import Foundation
import CoreBluetooth
import Core

/// Real Cardi K6 controller over Bluetooth.
///
/// Safety rules enforced here (see docs/BLE_SAFETY.md):
/// - Only devices advertising FFF0 are offered.
/// - Only service FFE0 / characteristic FFE2 is discovered; nothing else is
///   looked up, so nothing else can be written.
/// - FFE2 must be "write without response" (as captured) or it stays disabled.
/// - Every packet must pass `CardiProtocol.isAllowedPacket` (colour command only).
/// - Backstop rate limit of ≥0.095 s between writes on top of the pipeline's
///   10/s `WriteGate`.
/// - No notify subscription, no descriptor writes, no MTU requests.
/// - No auto-reconnect (phase 6 adds it, gated by Sync mode). `disconnect()`
///   fully frees the controller for Cardi Magic.
@MainActor
final class CardiBLEController: NSObject, ObservableObject, LightController {
    struct Candidate: Identifiable, Equatable {
        let id: UUID
        let name: String
        var rssi: Int
    }

    let displayName = "Cardi K6 (Bluetooth)"
    let profile = CardiProtocol.profile

    @Published private(set) var bluetoothState = "Not started"
    @Published private(set) var isScanning = false
    @Published private(set) var candidates: [Candidate] = []
    @Published private(set) var connectedName: String?
    @Published private(set) var status = "Not connected"
    @Published private(set) var isReady = false
    @Published private(set) var log: [String] = []
    @Published private(set) var writes = 0
    @Published private(set) var dropped = 0

    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connected: CBPeripheral?
    private var colourCharacteristic: CBCharacteristic?
    private var lastWrite: TimeInterval = 0
    private var wantsScan = false
    private static let minInterval: TimeInterval = 0.095

    private let advertisedService = CBUUID(string: CardiProtocol.advertisedService)
    private let serviceUUID = CBUUID(string: CardiProtocol.service)
    private let characteristicUUID = CBUUID(string: CardiProtocol.colourCharacteristic)

    /// Remembered controller (set when the user picks one).
    private(set) var savedID: UUID? {
        get { UserDefaults.standard.string(forKey: "cardi.peripheral").flatMap(UUID.init(uuidString:)) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: "cardi.peripheral") }
    }

    // MARK: Scanning / connecting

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
        note("Scanning for Cardi controllers…")
    }

    func connect(_ id: UUID) {
        guard let central, let p = peripherals[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else {
            note("Controller not found — scan first")
            return
        }
        disconnect()
        stopScan()
        peripherals[id] = p
        savedID = id
        connected = p
        connectedName = p.name ?? "(no name)"
        status = "Connecting…"
        note("Connecting to \(connectedName!)")
        central.connect(p, options: nil)
    }

    /// Connects to the remembered controller without scanning.
    func connectSaved() {
        guard let id = savedID else { status = "No controller chosen yet — scan and tap it"; return }
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
            pendingSavedConnect = true
            return
        }
        connect(id)
    }
    private var pendingSavedConnect = false

    /// Full disconnect; nothing reconnects afterwards.
    func disconnect() {
        if let p = connected { central?.cancelPeripheralConnection(p) }
        if connected != nil { note("Disconnected") }
        connected = nil
        colourCharacteristic = nil
        connectedName = nil
        isReady = false
        status = "Not connected"
    }

    // MARK: Writing

    @discardableResult
    func write(_ packet: Data, color: RGB) -> Bool {
        guard CardiProtocol.isAllowedPacket(packet) else {
            note("BLOCKED: packet is not a colour command")
            return false
        }
        guard isReady, let p = connected, let c = colourCharacteristic,
              c.uuid == characteristicUUID, c.service?.uuid == serviceUUID else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastWrite >= Self.minInterval, p.canSendWriteWithoutResponse else {
            dropped += 1
            return false
        }
        lastWrite = now
        p.writeValue(packet, for: c, type: .withoutResponse)
        writes += 1
        return true
    }

    func sendTest(_ colour: CardiProtocol.TestColour) {
        if write(colour.packet, color: colour.rgb) {
            note("Sent \(colour.rawValue): \(String(decoding: colour.packet, as: UTF8.self))")
        } else {
            note("Not sent (not ready or too fast) — tap again")
        }
    }

    private func note(_ s: String) {
        log.insert("\(Date().formatted(date: .omitted, time: .standard))  \(s)", at: 0)
        if log.count > 50 { log.removeLast() }
    }
}

extension CardiBLEController: CBCentralManagerDelegate {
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
            if state == .poweredOn && pendingSavedConnect, let id = savedID {
                pendingSavedConnect = false
                connect(id)
            }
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
            status = "Connected — checking FFE0/FFE2…"
            peripheral.delegate = self
            peripheral.discoverServices([serviceUUID])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription ?? "unknown"
        MainActor.assumeIsolated {
            guard peripheral == connected else { return }
            connected = nil
            connectedName = nil
            isReady = false
            status = "Failed to connect: \(msg)"
            note(status)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription
        MainActor.assumeIsolated {
            guard peripheral == connected else { return }
            connected = nil
            colourCharacteristic = nil
            connectedName = nil
            isReady = false
            status = msg.map { "Disconnected: \($0)" } ?? "Not connected"
            note(status)
        }
    }
}

extension CardiBLEController: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            guard let service = peripheral.services?.first(where: { $0.uuid == serviceUUID }) else {
                status = "This device has no FFE0 service — not a Cardi controller"
                note(status)
                return
            }
            peripheral.discoverCharacteristics([characteristicUUID], for: service)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            guard service.uuid == serviceUUID,
                  let c = service.characteristics?.first(where: { $0.uuid == characteristicUUID }),
                  c.properties.contains(.writeWithoutResponse) else {
                status = "FFE2 missing or not write-without-response — disabled"
                note(status)
                return
            }
            colourCharacteristic = c
            isReady = true
            status = "Ready"
            note("Ready on FFE0/FFE2")
        }
    }
}
