import Foundation

/// An sRGB colour with components in 0...1.
public struct RGB: Equatable, Hashable, Sendable, Codable {
    public var r: Double
    public var g: Double
    public var b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = RGB.clamp(r)
        self.g = RGB.clamp(g)
        self.b = RGB.clamp(b)
    }

    public init(r8: UInt8, g8: UInt8, b8: UInt8) {
        self.init(r: Double(r8) / 255, g: Double(g8) / 255, b: Double(b8) / 255)
    }

    public static let black = RGB(r: 0, g: 0, b: 0)
    public static let white = RGB(r: 1, g: 1, b: 1)
    /// Soft warm white used as the fallback for black-and-white covers.
    public static let softWarmWhite = RGB(r8: 255, g8: 180, b8: 110)

    /// Components rounded to 0...255.
    public var bytes: (r: UInt8, g: UInt8, b: UInt8) {
        (RGB.toByte(r), RGB.toByte(g), RGB.toByte(b))
    }

    /// Linear interpolation; `t` is clamped to 0...1.
    public func mixed(with other: RGB, t: Double) -> RGB {
        let t = RGB.clamp(t)
        return RGB(r: r + (other.r - r) * t,
                   g: g + (other.g - g) * t,
                   b: b + (other.b - b) * t)
    }

    static func clamp(_ x: Double) -> Double { x.isNaN ? 0 : min(1, max(0, x)) }
    static func toByte(_ x: Double) -> UInt8 { UInt8((clamp(x) * 255).rounded()) }
}

/// HSV with all components in 0...1 (hue 1.0 == 360°).
public struct HSV: Equatable, Sendable {
    public var h: Double
    public var s: Double
    public var v: Double

    public init(h: Double, s: Double, v: Double) {
        var hue = h.truncatingRemainder(dividingBy: 1)
        if hue < 0 { hue += 1 }
        self.h = hue
        self.s = RGB.clamp(s)
        self.v = RGB.clamp(v)
    }
}

extension RGB {
    public var hsv: HSV {
        let maxC = max(r, g, b), minC = min(r, g, b)
        let delta = maxC - minC
        var h = 0.0
        if delta > 0 {
            if maxC == r {
                h = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
            } else if maxC == g {
                h = (b - r) / delta + 2
            } else {
                h = (r - g) / delta + 4
            }
            h /= 6
        }
        let s = maxC == 0 ? 0 : delta / maxC
        return HSV(h: h, s: s, v: maxC)
    }

    public init(hsv: HSV) {
        let h6 = hsv.h * 6
        let c = hsv.v * hsv.s
        let x = c * (1 - abs(h6.truncatingRemainder(dividingBy: 2) - 1))
        let m = hsv.v - c
        let (r1, g1, b1): (Double, Double, Double)
        switch Int(h6) % 6 {
        case 0: (r1, g1, b1) = (c, x, 0)
        case 1: (r1, g1, b1) = (x, c, 0)
        case 2: (r1, g1, b1) = (0, c, x)
        case 3: (r1, g1, b1) = (0, x, c)
        case 4: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        self.init(r: r1 + m, g: g1 + m, b: b1 + m)
    }
}
