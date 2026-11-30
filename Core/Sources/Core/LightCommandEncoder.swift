import Foundation

/// Describes how a colour is turned into bytes for a specific controller.
///
/// IMPORTANT: Lumivibe ships **no** real Cardi profile yet. The packet format
/// will only be added once it has been captured from the real controller
/// (phase 5). Until then only the test/mock profile exists.
public struct PacketProfile: Codable, Equatable, Sendable {
    public enum Token: Codable, Equatable, Sendable {
        case literal(UInt8)
        case red
        case green
        case blue
        /// Two lowercase ASCII hex characters, e.g. 255 → "ff".
        case redHex
        case greenHex
        case blueHex
    }

    public var name: String
    public var tokens: [Token]
    /// Maximum writes per second. Hard-capped at 10 regardless of this value.
    public var maxWritesPerSecond: Double

    public init(name: String, tokens: [Token], maxWritesPerSecond: Double = 10) {
        self.name = name
        self.tokens = tokens
        self.maxWritesPerSecond = maxWritesPerSecond
    }

    /// Safety cap from the project constraints.
    public static let hardMaxWritesPerSecond: Double = 10

    /// Not a real device format. Used by MockController and unit tests only.
    public static let mock = PacketProfile(name: "mock", tokens: [.red, .green, .blue])
}

public enum LightCommandEncoder {
    public static func encode(_ color: RGB, profile: PacketProfile) -> Data {
        let (r, g, b) = color.bytes
        return Data(profile.tokens.flatMap { token -> [UInt8] in
            switch token {
            case .literal(let v): return [v]
            case .red: return [r]
            case .green: return [g]
            case .blue: return [b]
            case .redHex: return asciiHex(r)
            case .greenHex: return asciiHex(g)
            case .blueHex: return asciiHex(b)
            }
        })
    }

    static func asciiHex(_ v: UInt8) -> [UInt8] {
        let digits = Array("0123456789abcdef".utf8)
        return [digits[Int(v >> 4)], digits[Int(v & 0x0F)]]
    }
}

/// Decides whether a packet may be written now: drops duplicates and enforces
/// the rate limit. Callers keep ticking with the latest packet, so the final
/// colour still goes out once the window opens.
public struct WriteGate: Sendable {
    public let minInterval: TimeInterval
    private var lastSent: Data?
    private var lastTime: TimeInterval?

    public init(maxWritesPerSecond: Double = PacketProfile.hardMaxWritesPerSecond) {
        let rate = min(max(maxWritesPerSecond, 0.1), PacketProfile.hardMaxWritesPerSecond)
        self.minInterval = 1.0 / rate
    }

    /// Returns true (and records the write) if `packet` should be sent now.
    public mutating func shouldSend(_ packet: Data, at time: TimeInterval) -> Bool {
        if packet == lastSent { return false }
        if let lastTime, time - lastTime < minInterval - 1e-9 { return false }
        lastSent = packet
        lastTime = time
        return true
    }

    /// The last write did not go out (e.g. Bluetooth buffer full): keep the
    /// rate-limit timer but allow the same packet to be sent again.
    public mutating func markFailed() {
        lastSent = nil
    }

    /// Forget the last packet (e.g. after reconnecting) so the next one is sent.
    public mutating func reset() {
        lastSent = nil
        lastTime = nil
    }
}
