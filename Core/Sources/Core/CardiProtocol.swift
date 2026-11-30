import Foundation

/// Cardi K6 controller (ATW-FWD-A554) protocol, **captured from Cardi Magic's own
/// Bluetooth traffic** on 2026-11-30 (see docs/CARDI_CONTROLLER.md).
///
/// Lumivibe uses ONLY the colour command `<06rrggbb>` (ASCII, lowercase hex),
/// written without response to FFE0/FFE2 — exactly what Cardi Magic does.
public enum CardiProtocol {
    public static let advertisedService = "FFF0"
    public static let service = "FFE0"
    /// The ONLY characteristic Lumivibe may ever write to.
    public static let colourCharacteristic = "FFE2"

    /// `<06` RR GG BB `>` as ASCII.
    public static let profile = PacketProfile(
        name: "cardi-k6",
        tokens: [.literal(0x3C), .literal(0x30), .literal(0x36),
                 .redHex, .greenHex, .blueHex, .literal(0x3E)],
        maxWritesPerSecond: 10)

    public static func colourPacket(_ color: RGB) -> Data {
        LightCommandEncoder.encode(color, profile: profile)
    }

    /// Last line of defence: true only for a well-formed colour command
    /// (`<06` + 6 lowercase hex chars + `>`). Anything else must never be written.
    public static func isAllowedPacket(_ data: Data) -> Bool {
        let b = [UInt8](data)
        guard b.count == 10, b[0] == 0x3C, b[1] == 0x30, b[2] == 0x36, b[9] == 0x3E else { return false }
        let hex = Set("0123456789abcdef".utf8)
        return b[3...8].allSatisfy { hex.contains($0) }
    }

    /// Fixed colours for the supervised test screen.
    public enum TestColour: String, CaseIterable, Sendable {
        case red, green, blue, white, black

        public var rgb: RGB {
            switch self {
            case .red: return RGB(r: 1, g: 0, b: 0)
            case .green: return RGB(r: 0, g: 1, b: 0)
            case .blue: return RGB(r: 0, g: 0, b: 1)
            case .white: return .white
            case .black: return .black // never sent by Cardi Magic — this test checks it
            }
        }

        public var packet: Data { CardiProtocol.colourPacket(rgb) }
    }
}
