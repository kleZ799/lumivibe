import XCTest
@testable import Core

final class ColorExtractorTests: XCTestCase {
    let extractor = ColorExtractor()

    func image(_ parts: [(RGB, Int)]) -> [RGB] {
        parts.flatMap { Array(repeating: $0.0, count: $0.1) }
    }

    func hueDegrees(_ c: RGB) -> Double { c.hsv.h * 360 }

    func testSolidRed() {
        let r = extractor.extract(from: image([(RGB(r8: 220, g8: 20, b8: 30), 4096)]))
        XCTAssertFalse(r.isFallback)
        let h = hueDegrees(r.color)
        XCTAssertTrue(h < 10 || h > 350, "hue \(h)")
        XCTAssertLessThanOrEqual(r.color.hsv.v, 0.9 + 1e-9)
    }

    func testBlackAndWhiteFallsBack() {
        let r = extractor.extract(from: image([(.black, 2000), (.white, 1500), (RGB(r: 0.5, g: 0.5, b: 0.5), 596)]))
        XCTAssertTrue(r.isFallback)
        XCTAssertEqual(r.color, .black) // lights off for B/W covers
    }

    func testEmptyFallsBack() {
        XCTAssertTrue(extractor.extract(from: []).isFallback)
    }

    func testDarkPixelsAreIgnored() {
        // Very dark but "saturated" navy dominates; must be dropped (v < 0.2).
        let r = extractor.extract(from: image([(RGB(r8: 0, g8: 0, b8: 40), 3500), (RGB(r8: 30, g8: 200, b8: 60), 596)]))
        XCTAssertFalse(r.isFallback)
        let h = hueDegrees(r.color)
        XCTAssertTrue((100...160).contains(h), "expected green, hue \(h)")
    }

    func testMostlyGreyWithSmallVividPatch() {
        let r = extractor.extract(from: image([(RGB(r: 0.6, g: 0.6, b: 0.62), 3800), (RGB(r8: 20, g8: 90, b8: 250), 296)]))
        XCTAssertFalse(r.isFallback)
        let h = hueDegrees(r.color)
        XCTAssertTrue((200...240).contains(h), "expected blue, hue \(h)")
    }

    func testTooFewColourfulPixelsFallsBack() {
        // 1% colourful < 3% threshold.
        let r = extractor.extract(from: image([(.white, 4055), (RGB(r8: 255, g8: 0, b8: 0), 41)]))
        XCTAssertTrue(r.isFallback)
    }

    func testFadedCoverGetsBoostedColourNotWarmWhite() {
        // Pastel teal cover (s = 0.18) fails the strict pass but must not be warm white.
        let r = extractor.extract(from: image([(RGB(hsv: HSV(h: 0.5, s: 0.18, v: 0.7)), 4096)]))
        XCTAssertFalse(r.isFallback)
        XCTAssertTrue(r.isMuted)
        XCTAssertEqual(hueDegrees(r.color), 180, accuracy: 3)
        XCTAssertGreaterThanOrEqual(r.color.hsv.s, 0.55 - 1e-6)
    }

    func testNearGreyStillFallsBack() {
        let r = extractor.extract(from: image([(RGB(hsv: HSV(h: 0.1, s: 0.05, v: 0.7)), 4096)]))
        XCTAssertTrue(r.isFallback)
    }

    func testVividCoverIsNotMarkedMuted() {
        XCTAssertFalse(extractor.extract(from: image([(RGB(r8: 220, g8: 20, b8: 30), 100)])).isMuted)
    }

    func testScorePrefersVividOverSlightlyLargerMuted() {
        // 60% muted orange (s≈0.3) vs 40% vivid blue (s=1): 0.18 vs 0.40.
        let muted = RGB(hsv: HSV(h: 30.0 / 360, s: 0.3, v: 0.8))
        let vivid = RGB(hsv: HSV(h: 220.0 / 360, s: 1, v: 0.9))
        let r = extractor.extract(from: image([(muted, 600), (vivid, 400)]))
        let h = hueDegrees(r.color)
        XCTAssertTrue((210...230).contains(h), "hue \(h)")
        XCTAssertEqual(r.palette.first?.population ?? 0, 0.4, accuracy: 0.01)
    }

    func testSaturationBoostAndBrightnessCap() {
        let c = extractor.finish(RGB(hsv: HSV(h: 0.5, s: 0.5, v: 1.0)))
        XCTAssertEqual(c.hsv.s, 0.65, accuracy: 1e-6)
        XCTAssertEqual(c.hsv.v, 0.9, accuracy: 1e-6)
        let dark = extractor.finish(RGB(hsv: HSV(h: 0.5, s: 0.9, v: 0.3)))
        XCTAssertEqual(dark.hsv.v, 0.55, accuracy: 1e-6)
        XCTAssertEqual(dark.hsv.s, 1, accuracy: 1e-6)
    }

    func testDeterministic() {
        var pixels: [RGB] = []
        for i in 0..<4096 {
            pixels.append(RGB(r: Double(i % 64) / 63, g: Double((i / 64) % 64) / 63, b: 0.5))
        }
        XCTAssertEqual(extractor.extract(from: pixels), extractor.extract(from: pixels))
    }

    func testPaletteIsSortedAndPopulationsSumToOne() {
        let r = extractor.extract(from: image([(RGB(r8: 255, g8: 0, b8: 0), 1000), (RGB(r8: 0, g8: 255, b8: 0), 1000), (RGB(r8: 0, g8: 0, b8: 255), 1000)]))
        XCTAssertEqual(r.palette.map(\.population).reduce(0, +), 1, accuracy: 1e-9)
        XCTAssertEqual(r.palette.count, 3)
        XCTAssertEqual(r.palette.map(\.score), r.palette.map(\.score).sorted(by: >))
    }

    func testHex() {
        XCTAssertEqual(RGB(r8: 255, g8: 16, b8: 0).hex, "#FF1000")
    }
}
