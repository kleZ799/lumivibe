import XCTest
@testable import Core

final class CardiCandidateTests: XCTestCase {
    // Expected bytes are the published open-cardi vectors.
    func testTestColourPackets() {
        XCTAssertEqual([UInt8](CardiCandidate.TestColour.red.packet), [0xED, 0x49, 0xFF, 0x00, 0x00, 0xE9])
        XCTAssertEqual([UInt8](CardiCandidate.TestColour.green.packet), [0xED, 0x49, 0x00, 0xFF, 0x00, 0xE9])
        XCTAssertEqual([UInt8](CardiCandidate.TestColour.blue.packet), [0xED, 0x49, 0x00, 0x00, 0xFF, 0xE9])
        XCTAssertEqual([UInt8](CardiCandidate.TestColour.off.packet), [0xED, 0x49, 0x00, 0x00, 0x00, 0xE9])
    }

    func testArbitraryColour() {
        XCTAssertEqual([UInt8](CardiCandidate.colourPacket(RGB(r8: 0x60, g8: 0x30, b8: 0xCC))),
                       [0xED, 0x49, 0x60, 0x30, 0xCC, 0xE9])
    }

    func testRateIsBelowHardCap() {
        XCTAssertLessThanOrEqual(CardiCandidate.profile.maxWritesPerSecond, PacketProfile.hardMaxWritesPerSecond)
        XCTAssertEqual(WriteGate(maxWritesPerSecond: CardiCandidate.profile.maxWritesPerSecond).minInterval,
                       0.15, accuracy: 1e-9)
    }

    func testColourCharacteristicIsNotFlaggedAsFirmware() {
        XCTAssertFalse(BLESafety.risk(service: CardiCandidate.service,
                                      characteristic: CardiCandidate.colourCharacteristic).isDangerous)
    }
}
