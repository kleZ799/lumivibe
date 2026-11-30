import Foundation

/// CANDIDATE Cardi protocol — **not yet confirmed on the user's K6**.
///
/// Source: open-cardi (MIT, github.com/harshmandan/open-cardi), reverse-engineered
/// from Cardi Tech on K3/K4 kits. The user's controller (`ATW-FWD-A554`) matches
/// its fingerprint: advertises FFF0, GATT service FFE0 with FFE2 (writeNoResp)
/// and FFE1 (notify). Used ONLY by the supervised colour test until the user
/// confirms the lights react.
public enum CardiCandidate {
    public static let advertisedService = "FFF0"
    public static let service = "FFE0"
    /// The ONLY characteristic Lumivibe may ever write to.
    public static let colourCharacteristic = "FFE2"

    /// Vendor app waits ~150 ms between writes; stay at or below that rate.
    public static let minWriteInterval: TimeInterval = 0.15

    /// `ED 49 R G B E9` — solid colour, no checksum.
    public static let profile = PacketProfile(
        name: "cardi-candidate",
        tokens: [.literal(0xED), .literal(0x49), .red, .green, .blue, .literal(0xE9)],
        maxWritesPerSecond: 1 / minWriteInterval)

    public static func colourPacket(_ color: RGB) -> Data {
        LightCommandEncoder.encode(color, profile: profile)
    }

    /// Fixed colours offered by the supervised test. No arbitrary bytes.
    public enum TestColour: String, CaseIterable, Sendable {
        case red, green, blue, off

        public var rgb: RGB {
            switch self {
            case .red: return RGB(r: 1, g: 0, b: 0)
            case .green: return RGB(r: 0, g: 1, b: 0)
            case .blue: return RGB(r: 0, g: 0, b: 1)
            case .off: return .black // documented: all-zero colour = dark
            }
        }

        public var packet: Data { CardiCandidate.colourPacket(rgb) }
    }
}
