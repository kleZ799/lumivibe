import XCTest
@testable import Core

final class BLESafetyTests: XCTestCase {
    func testNormalize() {
        XCTAssertEqual(BLESafety.normalize("0000fe59-0000-1000-8000-00805f9b34fb"), "FE59")
        XCTAssertEqual(BLESafety.normalize("fe59"), "FE59")
        XCTAssertEqual(BLESafety.normalize("8ec90001-f315-4f60-9fb8-838830daea50"),
                       "8EC90001-F315-4F60-9FB8-838830DAEA50")
    }

    func testFlagsDFUService() {
        XCTAssertTrue(BLESafety.risk(service: "FE59").isDangerous)
        XCTAssertTrue(BLESafety.risk(service: "0000FE59-0000-1000-8000-00805F9B34FB").isDangerous)
    }

    func testFlagsOTACharacteristicInAnyService() {
        XCTAssertTrue(BLESafety.risk(service: "FFE0", characteristic: "00010203-0405-0607-0809-0a0b0c0d2b12").isDangerous)
    }

    func testOrdinaryServiceIsNotFlagged() {
        XCTAssertEqual(BLESafety.risk(service: "FFE0", characteristic: "FFE1"), .none)
        XCTAssertEqual(BLESafety.risk(service: "180A", characteristic: "2A29"), .none)
    }

    func testHexAndAscii() {
        let d = Data([0x41, 0x00, 0xFF])
        XCTAssertEqual(d.hexSpaced, "41 00 FF")
        XCTAssertEqual(d.asciiPreview, "A..")
    }
}
