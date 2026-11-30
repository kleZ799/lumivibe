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
/// - Auto-reconnect ONLY while `autoReconnect` is true (Sync mode). Handoff sets
///   it false first, then `disconnect()` cancels the link and any pending
///   connection, so nothing reconnects and Cardi Magic can take over.
/// - iOS state restoration (restore identifier) brings the connection back if
///   iOS terminated the app in the background.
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

    /// Reconnect automatically after drops. Only true in Sync mode.
    var autoReconnect = false {
        didSet { if !autoReconnect { reconnectTask?.cancel(); reconnectTask = nil } }
    }
    private var reconnectTask: Task<Void, Never>?
    private static let restoreID = "com.lumivibe.cardi.central"

    // MARK: Scanning / connecting

    /// Creates the central (with state restoration) if needed.
    /// Returns true if it already existed.
    @discardableResult
    func ensureCentral() -> Bool {
        if central != nil { return true }
        central = CBCentralManager(delegate: self, queue: .main,
                                   options: [CBCentralManagerOptionRestoreIdentifierKey: Self.restoreID])
        return false
    }

    func startScan() {
        wantsScan = true
        if !ensureCentral() { return } // scan starts once powered on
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
        guard let central, central.state == .poweredOn,
              let p = peripherals[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else {
            note("Controller not found — turn Bluetooth on and scan first")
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
        guard let id = savedID else { status = "No controller chosen yet — tap Find controller"; return }
        if !ensureCentral() || central?.state != .poweredOn {
            pendingSavedConnect = true // done in centralManagerDidUpdateState
            return
        }
        if connected?.identifier == id { return } // already connected or connecting
        connect(id)
    }
    private var pendingSavedConnect = false

    /// Full disconnect; cancels pending connections too.
    /// Callers that want nothing to reconnect must set `autoReconnect = false` first.
    func disconnect() {
        reconnectTask?.cancel()
        reconnectTask = nil
        pendingSavedConnect = false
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

    /// After a drop in Sync mode: queue a new connection. iOS keeps a pending
    /// connect open with no timeout, so it completes when the car is back in range.
    private func scheduleReconnect(_ p: CBPeripheral, delay: TimeInterval) {
        guard autoReconnect else { return }
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, !Task.isCancelled, self.autoReconnect, self.connected == nil,
                  let central = self.central, central.state == .poweredOn else { return }
            self.connected = p
            self.connectedName = p.name ?? "(no name)"
            self.status = "Waiting for the car lights…"
            self.note("Reconnecting (auto)")
            central.connect(p, options: nil)
        }
    }

    private func note(_ s: String) {
        log.insert("\(Date().formatted(date: .omitted, time: .standard))  \(s)", at: 0)
        if log.count > 50 { log.removeLast() }
    }
}

extension CardiBLEController: CBCentralManagerDelegate {
    /// iOS relaunched us in the background (or restored after termination).
    nonisolated func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        MainActor.assumeIsolated {
            guard let p = restored.first(where: { $0.identifier == savedID }) else { return }
            peripherals[p.identifier] = p
            guard autoReconnect else {
                // Handoff mode: make sure nothing is held.
                central.cancelPeripheralConnection(p)
                note("Restored link cancelled (Handoff mode)")
                return
            }
            connected = p
            connectedName = p.name ?? "(no name)"
            p.delegate = self
            note("Restored by iOS (\(p.state == .connected ? "connected" : "pending"))")
            if p.state == .connected {
                status = "Connected — checking FFE0/FFE2…"
                p.discoverServices([serviceUUID])
            } else {
                status = "Waiting for the car lights…"
            }
        }
    }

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
            if state == .poweredOn, pendingSavedConnect || (autoReconnect && connected == nil),
               let id = savedID {
                pendingSavedConnect = false
                connect(id)
            } else if state == .poweredOn, let p = connected, p.state == .disconnected, autoReconnect {
                central.connect(p, options: nil) // restored-but-idle peripheral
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
            scheduleReconnect(peripheral, delay: 3)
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
            scheduleReconnect(peripheral, delay: 1)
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
