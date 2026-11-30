import Foundation
import Core

/// Something that can receive encoded colour packets.
/// Implementations: `MockController` (phase 4), `CardiBLEController` (phase 5,
/// only after the real packet format is captured).
@MainActor
protocol LightController: AnyObject {
    var displayName: String { get }
    /// Packet format this controller expects.
    var profile: PacketProfile { get }
    /// True when a write would actually reach the lights.
    var isReady: Bool { get }
    /// Called by `LightPipeline` at most 10×/s and only when the packet changed.
    func write(_ packet: Data, color: RGB)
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

    func write(_ packet: Data, color: RGB) {
        recent.insert(Entry(time: Date(), packet: packet, color: color), at: 0)
        if recent.count > 30 { recent.removeLast(recent.count - 30) }
    }
}
