import XCTest
@testable import Core

final class CardiProtocolTests: XCTestCase {
    func bytes(_ hex: String) -> [UInt8] {
        hex.split(separator: " ").map { UInt8($0, radix: 16)! }
    }

    // Expected bytes copied from the captured Cardi Magic traffic.
    func testMatchesCapturedPresets() {
        XCTAssertEqual([UInt8](CardiProtocol.TestColour.red.packet), bytes("3C 30 36 66 66 30 30 30 30 3E"))
        XCTAssertEqual([UInt8](CardiProtocol.TestColour.green.packet), bytes("3C 30 36 30 30 66 66 30 30 3E"))
        XCTAssertEqual([UInt8](CardiProtocol.TestColour.blue.packet), bytes("3C 30 36 30 30 30 30 66 66 3E"))
        XCTAssertEqual([UInt8](CardiProtocol.TestColour.white.packet), bytes("3C 30 36 66 66 66 66 66 66 3E"))
    }

    func testMatchesCapturedWheelValue() {
        // "<062c00ff>" from the colour-wheel drag.
        let p = CardiProtocol.colourPacket(RGB(r8: 0x2C, g8: 0x00, b8: 0xFF))
        XCTAssertEqual(String(decoding: p, as: UTF8.self), "<062c00ff>")
    }

    func testAllowedPacketGuard() {
        XCTAssertTrue(CardiProtocol.isAllowedPacket(Data("<06a1b2c3>".utf8)))
        XCTAssertFalse(CardiProtocol.isAllowedPacket(Data("<0700>".utf8)))        // power: not allowed
        XCTAssertFalse(CardiProtocol.isAllowedPacket(Data("<020009>".utf8)))      // brightness: not allowed
        XCTAssertFalse(CardiProtocol.isAllowedPacket(Data("<06A1B2C3>".utf8)))    // uppercase: not what Cardi Magic sends
        XCTAssertFalse(CardiProtocol.isAllowedPacket(Data([0xED, 0x49, 0xFF, 0, 0, 0xE9])))
        XCTAssertFalse(CardiProtocol.isAllowedPacket(Data()))
        for c in CardiProtocol.TestColour.allCases {
            XCTAssertTrue(CardiProtocol.isAllowedPacket(c.packet))
        }
    }

    func testRateWithinHardCap() {
        XCTAssertLessThanOrEqual(CardiProtocol.profile.maxWritesPerSecond, PacketProfile.hardMaxWritesPerSecond)
    }

    func testColourCharacteristicNotFlagged() {
        XCTAssertFalse(BLESafety.risk(service: CardiProtocol.service,
                                      characteristic: CardiProtocol.colourCharacteristic).isDangerous)
    }

    func testWriteGateMarkFailedAllowsRetryButKeepsRate() {
        var g = WriteGate()
        let p = Data([1])
        XCTAssertTrue(g.shouldSend(p, at: 0))
        g.markFailed()
        XCTAssertFalse(g.shouldSend(p, at: 0.05)) // still rate-limited
        XCTAssertTrue(g.shouldSend(p, at: 0.1))   // same packet allowed again
    }
}
