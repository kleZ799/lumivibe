import Foundation

/// Result of picking a light colour from album art.
public struct ColorExtraction: Equatable, Sendable {
    public struct Swatch: Equatable, Sendable {
        public var color: RGB
        /// Share of the *kept* pixels in this cluster (0...1).
        public var population: Double
        public var score: Double
    }

    /// Colour to send to the lights (already boosted/capped).
    public var color: RGB
    /// Raw cluster centre the colour was derived from (nil for the fallback).
    public var source: RGB?
    /// Clusters, best score first.
    public var palette: [Swatch]
    /// True when the cover had too few colourful pixels (B/W, very dark…).
    public var isFallback: Bool
    /// True when the colour came from the second, looser pass (faded/pastel cover).
    public var isMuted: Bool = false

    public init(color: RGB, source: RGB?, palette: [Swatch], isFallback: Bool, isMuted: Bool = false) {
        self.color = color
        self.source = source
        self.palette = palette
        self.isFallback = isFallback
        self.isMuted = isMuted
    }
}

/// Picks one vivid colour from album art.
///
/// 1. Caller downsamples to ~64×64 and passes the pixels.
/// 2. Drop pixels with value < `minValue` or saturation < `minSaturation`.
/// 3. k-means (k = `clusterCount`) in RGB space, deterministic seeding.
/// 4. Best cluster = population × saturation.
/// 5. Boost saturation, clamp brightness into `minBrightness...maxBrightness`.
/// 6. Too few colourful pixels even after a looser second pass → `fallback` (lights off).
public struct ColorExtractor: Sendable {
    public var minValue: Double = 0.2
    public var minSaturation: Double = 0.25
    public var clusterCount: Int = 5
    public var maxIterations: Int = 12
    /// Minimum share of all pixels that must survive filtering, else fallback.
    public var minColorfulFraction: Double = 0.03
    public var saturationBoost: Double = 1.3
    /// Not in the original spec: very dark clusters are lifted so the LEDs
    /// don't look off. Set to 0 to disable.
    public var minBrightness: Double = 0.55
    public var maxBrightness: Double = 0.9
    /// Used for black-and-white covers. User choice (2026-11-30): lights off
    /// instead of the originally specified soft warm white (`RGB.softWarmWhite`).
    public var fallback: RGB = .black

    /// Second pass for faded/pastel covers that fail the strict filter.
    /// Only covers that fail this too (real black/white/grey) get warm white.
    public var mutedMinValue: Double = 0.15
    public var mutedMinSaturation: Double = 0.10
    public var mutedMinColorfulFraction: Double = 0.015
    /// Muted picks are pushed to at least this saturation so LEDs show a colour, not white.
    public var mutedOutputSaturation: Double = 0.55

    public init() {}

    public func extract(from pixels: [RGB]) -> ColorExtraction {
        guard !pixels.isEmpty else {
            return ColorExtraction(color: fallback, source: nil, palette: [], isFallback: true)
        }
        if let strict = pick(pixels, minValue: minValue, minSaturation: minSaturation,
                             fraction: minColorfulFraction) {
            return ColorExtraction(color: finish(strict.best), source: strict.best,
                                   palette: strict.palette, isFallback: false)
        }
        if let muted = pick(pixels, minValue: mutedMinValue, minSaturation: mutedMinSaturation,
                            fraction: mutedMinColorfulFraction) {
            var color = finish(muted.best)
            let hsv = color.hsv
            color = RGB(hsv: HSV(h: hsv.h, s: max(hsv.s, mutedOutputSaturation), v: hsv.v))
            return ColorExtraction(color: color, source: muted.best, palette: muted.palette,
                                   isFallback: false, isMuted: true)
        }
        return ColorExtraction(color: fallback, source: nil, palette: [], isFallback: true)
    }

    private func pick(_ pixels: [RGB], minValue: Double, minSaturation: Double,
                      fraction: Double) -> (best: RGB, palette: [ColorExtraction.Swatch])? {
        let kept = pixels.filter {
            let hsv = $0.hsv
            return hsv.v >= minValue && hsv.s >= minSaturation
        }
        let needed = max(1, Int((Double(pixels.count) * fraction).rounded(.up)))
        guard kept.count >= needed else { return nil }

        let clusters = Self.kMeans(kept, k: max(1, clusterCount), iterations: maxIterations)
        let total = Double(kept.count)
        let palette = clusters
            .map { c -> ColorExtraction.Swatch in
                let pop = Double(c.count) / total
                return .init(color: c.centre, population: pop, score: pop * c.centre.hsv.s)
            }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.population > $1.population }

        return (palette[0].color, palette)
    }

    /// Saturation boost + brightness clamp.
    public func finish(_ c: RGB) -> RGB {
        let hsv = c.hsv
        let s = min(1, hsv.s * saturationBoost)
        let v = min(maxBrightness, max(minBrightness, hsv.v))
        return RGB(hsv: HSV(h: hsv.h, s: s, v: v))
    }

    // MARK: - k-means

    struct Cluster { var centre: RGB; var count: Int }

    static func kMeans(_ points: [RGB], k: Int, iterations: Int) -> [Cluster] {
        var centres = seed(points, k: k)
        var assignment = [Int](repeating: 0, count: points.count)

        for _ in 0..<max(1, iterations) {
            var changed = false
            for (i, p) in points.enumerated() {
                let nearest = nearestIndex(p, centres)
                if assignment[i] != nearest { assignment[i] = nearest; changed = true }
            }
            var sums = [(r: Double, g: Double, b: Double, n: Int)](repeating: (0, 0, 0, 0), count: centres.count)
            for (i, p) in points.enumerated() {
                let a = assignment[i]
                sums[a].r += p.r; sums[a].g += p.g; sums[a].b += p.b; sums[a].n += 1
            }
            for j in centres.indices where sums[j].n > 0 {
                let n = Double(sums[j].n)
                centres[j] = RGB(r: sums[j].r / n, g: sums[j].g / n, b: sums[j].b / n)
            }
            if !changed { break }
        }

        var counts = [Int](repeating: 0, count: centres.count)
        for (i, p) in points.enumerated() {
            let a = nearestIndex(p, centres)
            assignment[i] = a
            counts[a] += 1
        }
        return centres.indices.compactMap { counts[$0] > 0 ? Cluster(centre: centres[$0], count: counts[$0]) : nil }
    }

    /// Deterministic k-means++ (fixed-seed RNG so the same cover → same colour).
    static func seed(_ points: [RGB], k: Int) -> [RGB] {
        var rng = SplitMix64(seed: 0x4C55_4D49_5649_4245) // "LUMIVIBE"
        var centres = [points[Int(rng.next() % UInt64(points.count))]]
        var dist = points.map { distance2($0, centres[0]) }
        while centres.count < k {
            let total = dist.reduce(0, +)
            if total <= 0 { break } // all remaining points identical to a centre
            var target = Double(rng.next() >> 11) / Double(1 << 53) * total
            var chosen = points.count - 1
            for (i, d) in dist.enumerated() {
                target -= d
                if target <= 0 && d > 0 { chosen = i; break }
            }
            let c = points[chosen]
            centres.append(c)
            for i in points.indices { dist[i] = min(dist[i], distance2(points[i], c)) }
        }
        return centres
    }

    static func nearestIndex(_ p: RGB, _ centres: [RGB]) -> Int {
        var best = 0
        var bestD = Double.infinity
        for (j, c) in centres.enumerated() {
            let d = distance2(p, c)
            if d < bestD { bestD = d; best = j }
        }
        return best
    }

    static func distance2(_ a: RGB, _ b: RGB) -> Double {
        let dr = a.r - b.r, dg = a.g - b.g, db = a.b - b.b
        return dr * dr + dg * dg + db * db
    }
}

/// Small deterministic PRNG.
struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension RGB {
    /// "#RRGGBB"
    public var hex: String {
        let (r, g, b) = bytes
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
