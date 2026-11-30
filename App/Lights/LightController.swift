import Foundation
import Core

/// Something that can receive encoded colour packets.
@MainActor
protocol LightController: AnyObject {
    var displayName: String { get }
    /// Packet format this controller expects.
    var profile: PacketProfile { get }
    /// True when a write would actually reach the lights.
    var isReady: Bool { get }
    /// Called by `LightPipeline` at most 10×/s and only when the packet changed.
    /// Returns false if the packet could not be sent (it will be retried).
    @discardableResult
    func write(_ packet: Data, color: RGB) -> Bool
}

/// Pretends to be the lights: records what would be sent. No Bluetooth.
@MainActor
final class MockController: LightController, ObservableObject {
    struct Entry: Identifiable {
        let id = UUID()
        let time: Date
        let packet: Data
        let color: RGB
    }

    let displayName = "Mock lights (no Bluetooth)"
    let profile = PacketProfile.mock
    var isReady: Bool { true }

    @Published private(set) var recent: [Entry] = []

    @discardableResult
    func write(_ packet: Data, color: RGB) -> Bool {
        recent.insert(Entry(time: Date(), packet: packet, color: color), at: 0)
        if recent.count > 30 { recent.removeLast(recent.count - 30) }
        return true
    }
}
