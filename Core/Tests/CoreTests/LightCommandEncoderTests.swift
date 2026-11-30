import XCTest
@testable import Core

final class LightCommandEncoderTests: XCTestCase {
    func testMockProfile() {
        let data = LightCommandEncoder.encode(RGB(r8: 1, g8: 2, b8: 3), profile: .mock)
        XCTAssertEqual([UInt8](data), [1, 2, 3])
    }

    func testTemplateWithLiterals() {
        // Synthetic profile for testing the template engine — NOT a real device format.
        let p = PacketProfile(name: "test", tokens: [.literal(0xAA), .blue, .green, .red, .literal(0x55)])
        let data = LightCommandEncoder.encode(RGB(r8: 10, g8: 20, b8: 30), profile: p)
        XCTAssertEqual([UInt8](data), [0xAA, 30, 20, 10, 0x55])
    }

    func testProfileCodableRoundTrip() throws {
        let p = PacketProfile(name: "t", tokens: [.literal(7), .red])
        let back = try JSONDecoder().decode(PacketProfile.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(back, p)
    }

    func testWriteGateDropsDuplicates() {
        var g = WriteGate()
        let a = Data([1, 2, 3])
        XCTAssertTrue(g.shouldSend(a, at: 0))
        XCTAssertFalse(g.shouldSend(a, at: 5))
    }

    func testWriteGateRateLimit() {
        var g = WriteGate(maxWritesPerSecond: 10)
        XCTAssertTrue(g.shouldSend(Data([1]), at: 0))
        XCTAssertFalse(g.shouldSend(Data([2]), at: 0.05))
        XCTAssertTrue(g.shouldSend(Data([2]), at: 0.1))
    }

    func testWriteGateHardCap() {
        let g = WriteGate(maxWritesPerSecond: 1000)
        XCTAssertEqual(g.minInterval, 0.1, accuracy: 1e-9)
    }

    func testResetAllowsResend() {
        var g = WriteGate()
        XCTAssertTrue(g.shouldSend(Data([1]), at: 0))
        g.reset()
        XCTAssertTrue(g.shouldSend(Data([1]), at: 0.01))
    }
}
