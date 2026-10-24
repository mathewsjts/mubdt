import CoreGraphics
import Foundation
import ImageIO

/// Index used for unexplored / unreadable tiles in every color grid.
public let unknownColor: UInt8 = 255

/// Shared minimap palette. Map files and screen captures are both reduced to indices
/// into this palette so they can be compared byte by byte.
public final class Palette: @unchecked Sendable {
    public struct RGB: Hashable, Sendable {
        public var r: UInt8, g: UInt8, b: UInt8
        var key: UInt32 { UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b) }
    }

    private let lock = NSLock()
    private var entries: [RGB] = []
    private var lookup: [UInt32: UInt8] = [:]

    /// Squared RGB distance accepted when mapping a captured pixel to the palette.
    public var maxDistanceSquared = 3 * 48 * 48

    public init() {}

    public var colors: [RGB] {
        lock.withLock { entries }
    }

    /// Exact index for a map file color, registering it if new. Black means unexplored.
    func indexRegistering(r: UInt8, g: UInt8, b: UInt8) -> UInt8 {
        if r < 8 && g < 8 && b < 8 { return unknownColor }
        let key = RGB(r: r, g: g, b: b).key
        return lock.withLock {
            if let idx = lookup[key] { return idx }
            guard entries.count < Int(unknownColor) else { return unknownColor }
            let idx = UInt8(entries.count)
            entries.append(RGB(r: r, g: g, b: b))
            lookup[key] = idx
            return idx
        }
    }

    /// Nearest palette index for a captured pixel, or `unknownColor` when nothing is close.
    public func nearest(r: UInt8, g: UInt8, b: UInt8) -> UInt8 {
        nearestWithDistance(r: r, g: g, b: b).index
    }

    /// Nearest palette index and its squared RGB distance; black counts as an exact `unknownColor`.
    public func nearestWithDistance(r: UInt8, g: UInt8, b: UInt8) -> (index: UInt8, distance: Int) {
        if Int(r) + Int(g) + Int(b) < 40 { return (unknownColor, Int(r) * Int(r) + Int(g) * Int(g) + Int(b) * Int(b)) }
        let snapshot = colors
        var best = unknownColor
        var bestDistance = Int.max
        for (i, c) in snapshot.enumerated() {
            let dr = Int(c.r) - Int(r), dg = Int(c.g) - Int(g), db = Int(c.b) - Int(b)
            let d = dr * dr + dg * dg + db * db
            if d < bestDistance {
                bestDistance = d
                best = UInt8(i)
            }
        }
        return bestDistance <= maxDistanceSquared ? (best, bestDistance) : (unknownColor, bestDistance)
    }

    /// 256-entry RGB table for an indexed CGColorSpace; index 255 is black.
    func colorTable() -> [UInt8] {
        var table = [UInt8](repeating: 0, count: 256 * 3)
        for (i, c) in colors.enumerated() {
            table[i * 3] = c.r
            table[i * 3 + 1] = c.g
            table[i * 3 + 2] = c.b
        }
        return table
    }

    /// Builds a CGImage from palette indices (1 byte per pixel).
    public func makeImage(indices: [UInt8], width: Int, height: Int) -> CGImage? {
        var table = colorTable()
        guard let base = CGColorSpace(name: CGColorSpace.sRGB),
              let space = CGColorSpace(indexedBaseSpace: base, last: 255, colorTable: &table),
              let provider = CGDataProvider(data: Data(indices) as CFData)
        else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }
}

/// RGBA8 pixels of an image (or a region of it) converted to sRGB.
public struct RGBABuffer {
    public let width: Int
    public let height: Int
    public var bytes: [UInt8]

    /// - Parameter rawColors: keep the stored color values instead of converting to sRGB. Screen
    ///   captures are tagged with the display's color space (e.g. Display P3) but hold the colors the
    ///   client drew unconverted, so converting them would shift the minimap palette.
    public init?(image: CGImage, crop: CGRect? = nil, rawColors: Bool = false) {
        let source: CGImage
        if let crop {
            guard let cropped = image.cropping(to: crop.integral) else { return nil }
            source = cropped
        } else {
            source = image
        }
        width = source.width
        height = source.height
        bytes = [UInt8](repeating: 0, count: width * height * 4)
        let ok = bytes.withUnsafeMutableBytes { ptr -> Bool in
            guard let ctx = CGContext(
                data: ptr.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: rawColors && source.colorSpace?.model == .rgb ? source.colorSpace! : CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        if !ok { return nil }
    }

    @inline(__always)
    public func pixel(_ x: Int, _ y: Int) -> (UInt8, UInt8, UInt8) {
        let i = (y * width + x) * 4
        return (bytes[i], bytes[i + 1], bytes[i + 2])
    }
}

public func writePNG(_ image: CGImage, to url: URL) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
}

public func loadCGImage(url: URL) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}

public func loadCGImage(data: Data) -> CGImage? {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}

