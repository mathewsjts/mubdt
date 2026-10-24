import CoreGraphics
import Foundation

/// The Harmonia read from the row of dots next to the experience bar.
public struct HarmonyReading: Equatable, Sendable {
    /// Full dots, from 0 to `HarmonyReader.dots`.
    public var harmony: Int
    /// The row of dots, in captured window pixels.
    public var area: CGRect

    public init(harmony: Int, area: CGRect) {
        self.harmony = harmony
        self.area = area
    }
}

public enum HarmonyReader {
    /// Dots in the row: the most Harmonia a Monk holds.
    public static let dots = 5

    /// - Parameters:
    ///   - image: the whole client window.
    ///   - area: the row of dots, already known (selected by hand or found in a previous frame);
    ///     found near the top of the window when nil.
    /// - Returns: nil when there is no row of dots (around `area`, when given).
    public static func read(image: CGImage, area: CGRect? = nil) -> HarmonyReading? {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let region: CGRect
        if let area {
            // A selection dragged by hand may cut through the dots at its ends.
            region = area.integral.insetBy(dx: -16, dy: -16).intersection(bounds)
        } else {
            region = CGRect(x: 0, y: 0, width: image.width, height: min(image.height, max(300, image.height / 3)))
        }
        guard !region.isNull, region.width >= 20, region.height >= 8,
              let buffer = RGBABuffer(image: image, crop: region, rawColors: true),
              let row = findRow(in: buffer)
        else { return nil }
        return HarmonyReading(harmony: row.harmony, area: row.area.offsetBy(dx: region.minX, dy: region.minY))
    }

    /// A dot: a full one is an orange ring around an orange center, an empty one a dark gray disc.
    /// The ring and the disc are about as wide as high and the same size, so `full` tells them apart.
    struct Dot {
        var minX, minY, maxX, maxY: Int
        var full: Bool

        var size: Int { max(maxX - minX, maxY - minY) + 1 }
        var midX: Int { (minX + maxX) / 2 }
        var midY: Int { (minY + maxY) / 2 }

        func isTwin(of other: Dot) -> Bool {
            abs(size - other.size) <= max(3, other.size / 6) && abs(midY - other.midY) <= 2
        }
    }

    /// The first row of `dots` twin dots at a steady pitch, full ones first (the Harmonia fills
    /// from the left).
    static func findRow(in buffer: RGBABuffer) -> (harmony: Int, area: CGRect)? {
        let found = (blobs(in: buffer, matching: isOrange).map { Dot(blob: $0, full: true) }
            + blobs(in: buffer, matching: isDark).map { Dot(blob: $0, full: false) })
            .filter(\.isRound)
            .sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
        for first in found {
            let twins = found.filter { $0.isTwin(of: first) && $0.midX > first.midX }
            // Next to each other, with a gap narrower than a dot.
            guard let second = twins.filter({ $0.midX - first.midX <= 2 * first.size }).min(by: { $0.midX < $1.midX })
            else { continue }
            let pitch = second.midX - first.midX
            var row = [first]
            for k in 1..<dots {
                guard let next = twins.first(where: { abs($0.midX - (first.midX + k * pitch)) <= 2 }) else { break }
                row.append(next)
            }
            guard row.count == dots else { continue }
            let harmony = row.prefix { $0.full }.count
            guard row.dropFirst(harmony).allSatisfy({ !$0.full }) else { continue }
            let minX = row.map(\.minX).min()!, maxX = row.map(\.maxX).max()!
            let minY = row.map(\.minY).min()!, maxY = row.map(\.maxY).max()!
            return (harmony, CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
        }
        return nil
    }

    /// Bounding boxes of the 4-connected groups of pixels that match.
    static func blobs(
        in buffer: RGBABuffer,
        matching matches: ((UInt8, UInt8, UInt8)) -> Bool
    ) -> [(minX: Int, minY: Int, maxX: Int, maxY: Int)] {
        let w = buffer.width, h = buffer.height
        var mask = [Bool](repeating: false, count: w * h)
        for y in 0..<h {
            for x in 0..<w { mask[y * w + x] = matches(buffer.pixel(x, y)) }
        }
        var found: [(minX: Int, minY: Int, maxX: Int, maxY: Int)] = []
        var stack: [Int] = []
        for start in 0..<(w * h) where mask[start] {
            mask[start] = false
            stack.append(start)
            var box = (minX: start % w, minY: start / w, maxX: start % w, maxY: start / w)
            while let i = stack.popLast() {
                let x = i % w, y = i / w
                box = (min(box.minX, x), min(box.minY, y), max(box.maxX, x), max(box.maxY, y))
                for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
                where nx >= 0 && nx < w && ny >= 0 && ny < h && mask[ny * w + nx] {
                    mask[ny * w + nx] = false
                    stack.append(ny * w + nx)
                }
            }
            found.append(box)
        }
        return found
    }

    /// The ring of a full dot: from light orange (218, 162, 89) to dark (168, 105, 31).
    static func isOrange(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        let r = Int(p.0), g = Int(p.1), b = Int(p.2)
        return r >= 150 && r > g && r - b >= 60
    }

    /// An empty dot: gray from 32 to 49, on a panel from 55 up.
    static func isDark(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        !VitalsReader.isSaturated(p) && max(p.0, p.1, p.2) < 50
    }
}

extension HarmonyReader.Dot {
    init(blob: (minX: Int, minY: Int, maxX: Int, maxY: Int), full: Bool) {
        self.init(minX: blob.minX, minY: blob.minY, maxX: blob.maxX, maxY: blob.maxY, full: full)
    }

    /// About as wide as high, and the size of a dot (11 px wide at 1x, 22 on Retina).
    var isRound: Bool {
        let w = maxX - minX + 1, h = maxY - minY + 1
        return (8...60).contains(size) && abs(w - h) <= max(2, size / 8)
    }
}
