import CoreGraphics
import Foundation

/// Where the HP and Mana bars are, in captured window pixels: the inside of each bar, between
/// its frames, where the fill can be drawn.
public struct VitalsAreas: Codable, Equatable, Sendable {
    public var hp: CGRect
    public var mana: CGRect

    public init(hp: CGRect, mana: CGRect) {
        self.hp = hp
        self.mana = mana
    }
}

/// HP and Mana read from the bars at the top of the client window.
public struct VitalsReading: Equatable, Sendable {
    /// Fractions from 0 to 1.
    public var hp: Double
    public var mana: Double
    public var areas: VitalsAreas

    public init(hp: Double, mana: Double, areas: VitalsAreas) {
        self.hp = hp
        self.mana = mana
        self.areas = areas
    }
}

public enum VitalsReader {
    /// - Parameters:
    ///   - image: the whole client window.
    ///   - areas: bar areas already known (selected by hand or found in a previous frame); found
    ///     near the top of the window when nil.
    /// - Returns: nil when no plausible bars are found.
    public static func read(image: CGImage, areas: VitalsAreas? = nil) -> VitalsReading? {
        guard let areas = areas ?? findAreas(image: image),
              let hp = fill(image: image, area: areas.hp),
              let mana = fill(image: image, area: areas.mana)
        else { return nil }
        return VitalsReading(hp: hp, mana: mana, areas: areas)
    }

    /// The fill is the saturated part of a bar and the empty part is dark gray. A column counts as
    /// filled when any of its pixels is saturated, so the fill color (green, yellow, red, blue)
    /// doesn't matter and the white "148/155" text centered on the bar doesn't hide it.
    static func fill(image: CGImage, area: CGRect) -> Double? {
        let area = area.integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard area.width >= 10, area.height >= 1, let buffer = RGBABuffer(image: image, crop: area, rawColors: true) else { return nil }
        var right = 0
        for x in 0..<buffer.width where (0..<buffer.height).contains(where: { isSaturated(buffer.pixel(x, $0)) }) {
            right = x + 1
        }
        return Double(right) / Double(buffer.width)
    }

    /// The bars are drawn side by side near the top of the window: HP on the left, Mana on the
    /// right, same height and width, separated by a gray frame. The Mana fill always starts at the
    /// left of its bar, so a blue band's left edge is where the search starts.
    static func findAreas(image: CGImage) -> VitalsAreas? {
        let searchHeight = min(image.height, max(300, image.height / 3))
        guard image.width >= 100, searchHeight >= 6,
              let buffer = RGBABuffer(image: image, crop: CGRect(x: 0, y: 0, width: image.width, height: searchHeight), rawColors: true)
        else { return nil }
        let w = buffer.width, h = buffer.height
        var blue = [Bool](repeating: false, count: w * h)
        for y in 0..<h {
            for x in 0..<w { blue[y * w + x] = isManaBlue(buffer.pixel(x, y)) }
        }
        func isBlue(_ x: Int, _ y: Int) -> Bool { x >= 0 && x < w && y >= 0 && y < h && blue[y * w + x] }

        var tried = Set<Int>()
        for y in 0..<h {
            for x in 0..<(w - 4) where isBlue(x, y) && !isBlue(x - 1, y) && (1...4).allSatisfy({ isBlue(x + $0, y) }) {
                // Rows of the band: blue just right of the edge, around this row.
                var top = y, bottom = y
                while isBlue(x + 2, top - 1) { top -= 1 }
                while isBlue(x + 2, bottom + 1) { bottom += 1 }
                guard tried.insert(top * w + x).inserted else { continue }
                if let areas = barsBeside(manaEdge: x, rows: top...bottom, buffer: buffer) { return areas }
            }
        }
        return nil
    }

    /// Checks that a blue band starting at `manaEdge` is the Mana bar with the HP bar to its left.
    static func barsBeside(manaEdge: Int, rows: ClosedRange<Int>, buffer: RGBABuffer) -> VitalsAreas? {
        guard (6...80).contains(rows.count) else { return nil }
        let w = buffer.width
        // A frame column is mid gray from top to bottom of the band. Text and fill never are.
        func isFrame(_ x: Int) -> Bool {
            guard x >= 0, x < w else { return true }
            let gray = rows.filter { isFrameGray(buffer.pixel(x, $0)) }.count
            return Double(gray) >= 0.8 * Double(rows.count)
        }
        /// Last inside column before the frame, walking from `start` by `step`.
        func inside(from start: Int, step: Int, limit: Int = .max) -> Int? {
            var x = start, steps = 0
            while !(0..<4).allSatisfy({ isFrame(x + $0 * step) }) {
                x += step
                steps += 1
                if x < 0 || x >= w || steps > limit { return nil }
            }
            return x - step
        }

        guard let manaLeft = inside(from: manaEdge - 1, step: -1, limit: 4),
              let manaRight = inside(from: manaEdge, step: 1)
        else { return nil }
        // Cross the frame between the bars.
        var hpRight = manaLeft - 1, separator = 0
        while hpRight >= 0 && isFrame(hpRight) {
            hpRight -= 1
            separator += 1
            if separator > 60 { return nil }
        }
        guard separator >= 4, hpRight > 0, let hpLeft = inside(from: hpRight, step: -1) else { return nil }

        let hpWidth = hpRight - hpLeft + 1, manaWidth = manaRight - manaLeft + 1
        guard manaWidth >= 60, abs(hpWidth - manaWidth) <= max(4, manaWidth / 100) else { return nil }
        let y = CGFloat(rows.lowerBound), height = CGFloat(rows.count)
        return VitalsAreas(
            hp: CGRect(x: CGFloat(hpLeft), y: y, width: CGFloat(hpWidth), height: height),
            mana: CGRect(x: CGFloat(manaLeft), y: y, width: CGFloat(manaWidth), height: height)
        )
    }

    static func isSaturated(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        Int(max(p.0, p.1, p.2)) - Int(min(p.0, p.1, p.2)) >= 40
    }

    static func isManaBlue(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        let r = Int(p.0), g = Int(p.1), b = Int(p.2)
        return b >= 70 && b - r >= 50 && b - g >= 30
    }

    static func isFrameGray(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        let v = max(p.0, p.1, p.2)
        return !isSaturated(p) && v >= 50 && v < 170
    }
}
