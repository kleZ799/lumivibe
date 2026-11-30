import Foundation

/// Flags Bluetooth services/characteristics that look like firmware update
/// (DFU / OTA) endpoints, so the app never reads or writes them.
///
/// This is a *deny-list for extra caution*, not the safety mechanism itself:
/// the BLE Explorer contains no write code at all, and the real controller
/// (phase 5) may only write to one explicitly confirmed characteristic UUID.
public enum BLESafety {
    public enum Risk: Equatable, Sendable {
        case none
        case firmwareUpdate(String)

        public var isDangerous: Bool { self != .none }
    }

    /// Known firmware-update services (normalised UUID → description).
    static let firmwareServices: [String: String] = [
        "FE59": "Nordic Secure DFU",
        "00001530-1212-EFDE-1523-785FEABCD123": "Nordic Legacy DFU",
        "1D14D6EE-FD63-4FA1-BFA4-8F47B42119F0": "Silicon Labs OTA",
        "F000FFC0-0451-4000-B000-000000000000": "TI OAD firmware update",
        "FEF5": "Dialog SUOTA firmware update",
        "00010203-0405-0607-0809-0A0B0C0D1912": "Telink vendor service (contains OTA)",
    ]

    /// Known firmware-update characteristics.
    static let firmwareCharacteristics: [String: String] = [
        "8EC90001-F315-4F60-9FB8-838830DAEA50": "Nordic DFU control point",
        "8EC90002-F315-4F60-9FB8-838830DAEA50": "Nordic DFU packet",
        "8EC90003-F315-4F60-9FB8-838830DAEA50": "Nordic buttonless DFU",
        "00001531-1212-EFDE-1523-785FEABCD123": "Nordic legacy DFU control",
        "00001532-1212-EFDE-1523-785FEABCD123": "Nordic legacy DFU packet",
        "00010203-0405-0607-0809-0A0B0C0D2B12": "Telink OTA",
        "F000FFC1-0451-4000-B000-000000000000": "TI OAD image identify",
        "F000FFC2-0451-4000-B000-000000000000": "TI OAD image block",
    ]

    /// Upper-cases and shortens Bluetooth-base UUIDs ("0000FE59-0000-1000-8000-00805F9B34FB" → "FE59").
    public static func normalize(_ uuid: String) -> String {
        let u = uuid.uppercased()
        let suffix = "-0000-1000-8000-00805F9B34FB"
        if u.count == 36, u.hasSuffix(suffix), u.hasPrefix("0000") {
            return String(u.dropFirst(4).prefix(4))
        }
        return u
    }

    public static func risk(service: String, characteristic: String? = nil) -> Risk {
        if let c = characteristic, let why = firmwareCharacteristics[normalize(c)] {
            return .firmwareUpdate(why)
        }
        if let why = firmwareServices[normalize(service)] {
            return .firmwareUpdate(why)
        }
        return .none
    }
}

extension Data {
    /// "AA 01 FF"
    public var hexSpaced: String { map { String(format: "%02X", $0) }.joined(separator: " ") }

    /// Printable ASCII or "." per byte.
    public var asciiPreview: String {
        String(map { (0x20...0x7E).contains($0) ? Character(UnicodeScalar($0)) : "." })
    }
}
