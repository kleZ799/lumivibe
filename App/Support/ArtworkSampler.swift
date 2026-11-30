import CoreGraphics
import ImageIO
import Foundation
import Core

/// Turns downloaded album-art bytes into a ~64×64 grid of RGB pixels for Core.
enum ArtworkSampler {
    static func pixels(fromImageData data: Data, side: Int = 64) -> [RGB]? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return pixels(from: image, side: side)
    }

    static func pixels(from image: CGImage, side: Int = 64) -> [RGB]? {
        let bytesPerRow = side * 4
        var buffer = [UInt8](repeating: 0, count: side * bytesPerRow)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let drawn: Bool = buffer.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: side, height: side,
                                      bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        var result: [RGB] = []
        result.reserveCapacity(side * side)
        for i in stride(from: 0, to: buffer.count, by: 4) {
            result.append(RGB(r8: buffer[i], g8: buffer[i + 1], b8: buffer[i + 2]))
        }
        return result
    }
}
