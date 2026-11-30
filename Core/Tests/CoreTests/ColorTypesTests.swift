import XCTest
@testable import Core

final class ColorTypesTests: XCTestCase {
    func testClampsAndBytes() {
        let c = RGB(r: 1.5, g: -1, b: 0.5)
        XCTAssertEqual(c.r, 1)
        XCTAssertEqual(c.g, 0)
        XCTAssertEqual(c.bytes.b, 128)
    }

    func testHSVRoundTrip() {
        let samples: [RGB] = [
            RGB(r8: 255, g8: 0, b8: 0), RGB(r8: 0, g8: 255, b8: 0), RGB(r8: 0, g8: 0, b8: 255),
            RGB(r8: 12, g8: 200, b8: 180), RGB(r8: 250, g8: 100, b8: 220), .black, .white,
        ]
        for c in samples {
            let back = RGB(hsv: c.hsv)
            XCTAssertEqual(back.r, c.r, accuracy: 1e-9)
            XCTAssertEqual(back.g, c.g, accuracy: 1e-9)
            XCTAssertEqual(back.b, c.b, accuracy: 1e-9)
        }
    }

    func testKnownHSV() {
        let blue = RGB(r: 0, g: 0, b: 1).hsv
        XCTAssertEqual(blue.h, 2.0 / 3.0, accuracy: 1e-9)
        XCTAssertEqual(blue.s, 1)
        XCTAssertEqual(blue.v, 1)
        XCTAssertEqual(RGB(r: 0.5, g: 0.5, b: 0.5).hsv.s, 0)
        XCTAssertEqual(RGB(r: 1, g: 0, b: 0.5).hsv.h, 11.0 / 12.0, accuracy: 1e-9)
    }

    func testMix() {
        let m = RGB.black.mixed(with: .white, t: 0.5)
        XCTAssertEqual(m.r, 0.5, accuracy: 1e-9)
    }
}
