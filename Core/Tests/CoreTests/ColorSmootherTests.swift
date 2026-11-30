import XCTest
@testable import Core

final class ColorSmootherTests: XCTestCase {
    func testFadesOverDuration() {
        var s = ColorSmoother(initial: .black, duration: 1)
        s.setTarget(.white, at: 10)
        XCTAssertEqual(s.color(at: 10), .black)
        XCTAssertEqual(s.color(at: 10.5).r, 0.5, accuracy: 1e-9) // smoothstep midpoint
        XCTAssertEqual(s.color(at: 11), .white)
        XCTAssertFalse(s.isSettled(at: 10.5))
        XCTAssertTrue(s.isSettled(at: 11))
    }

    func testRetargetMidFadeDoesNotJump() {
        var s = ColorSmoother(initial: .black, duration: 1)
        s.setTarget(.white, at: 0)
        let mid = s.color(at: 0.5)
        s.setTarget(RGB(r: 1, g: 0, b: 0), at: 0.5)
        XCTAssertEqual(s.color(at: 0.5), mid)
    }

    func testSameTargetIsNoOp() {
        var s = ColorSmoother(initial: .black, duration: 1)
        s.setTarget(.white, at: 0)
        s.setTarget(.white, at: 0.9) // must not restart the fade
        XCTAssertTrue(s.isSettled(at: 1.0))
    }

    func testZeroDurationSnaps() {
        var s = ColorSmoother(initial: .black, duration: 0)
        s.setTarget(.white, at: 0)
        XCTAssertEqual(s.color(at: 0), .white)
    }
}
