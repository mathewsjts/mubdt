import CoreGraphics
import Foundation

/// HP or Mana: one of the two bars the Healer reads, and what a Regra de cura watches.
public enum VitalsBar: String, Codable, CaseIterable, Sendable {
    case hp, mana

    public var label: String {
        switch self {
        case .hp: "HP"
        case .mana: "Mana"
        }
    }

    public var other: VitalsBar {
        switch self {
        case .hp: .mana
        case .mana: .hp
        }
    }
}

/// Where the HP and Mana bars are, in captured window pixels: the inside of each bar, between
/// its frames, where the fill can be drawn.
public struct VitalsAreas: Codable, Equatable, Sendable {
    public var hp: CGRect
    public var mana: CGRect

    public init(hp: CGRect, mana: CGRect) {
        self.hp = hp
        self.mana = mana
    }

    public subscript(bar: VitalsBar) -> CGRect {
        switch bar {
        case .hp: hp
        case .mana: mana
        }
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

    /// The fraction (0 to 1) read from `bar`.
    public subscript(bar: VitalsBar) -> Double {
        switch bar {
        case .hp: hp
        case .mana: mana
        }
    }
}

public enum VitalsReader {
    /// - Parameters:
    ///   - image: the whole client window.
    ///   - areas: bar areas already known (selected by hand or found in a previous frame); found
    ///     near the top of the window when nil.
    /// - Returns: nil when no plausible bars are found. Given areas are checked too, so areas
    ///   cached from an earlier frame give nil once they no longer show the bars (window resized,
    ///   menu or login screen over them).
    public static func read(image: CGImage, areas: VitalsAreas? = nil) -> VitalsReading? {
        guard let areas = areas ?? findAreas(image: image),
              let hp = measure(image: image, around: areas.hp),
              let mana = measure(image: image, around: areas.mana),
              // The HP bar is never empty while the character is alive and in game.
              hp.fill > 0
        else { return nil }
        return VitalsReading(hp: hp.fill, mana: mana.fill, areas: VitalsAreas(hp: hp.area, mana: mana.area))
    }

    /// Finds the inside of the bar around `area` (which may overshoot or fall short of it by a few
    /// percent of its width, as a selection dragged by hand does) and measures its fill.
    ///
    /// The fill is the saturated part of a bar and the empty part is dark gray. A column counts as
    /// filled when any of its pixels is saturated, so the fill color (green, yellow, red, blue)
    /// doesn't matter and the white "148/155" text centered on the bar doesn't hide it.
    /// nil when the area doesn't look like a bar: framed in gray on both ends, saturated up to the
    /// end of the fill and dark gray after it.
    static func measure(image: CGImage, around area: CGRect) -> (fill: Double, area: CGRect)? {
        let area = area.integral
        guard area.width >= 10, area.height >= 1 else { return nil }
        let reach = max(16, Int(area.width) / 25)
        let outer = area.insetBy(dx: CGFloat(-reach - 2), dy: 0)
            .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard !outer.isNull, let buffer = RGBABuffer(image: image, crop: outer, rawColors: true) else { return nil }
        let ox = Int(outer.minX), oy = Int(outer.minY)
        let x0 = Int(area.minX) - ox, x1 = Int(area.maxX) - ox

        // Ends: the frame columns, mid gray from top to bottom, nearest to each end of the area.
        func isFrame(_ x: Int) -> Bool {
            guard x >= 0, x < buffer.width else { return false }
            return 5 * (0..<buffer.height).filter { isFrameGray(buffer.pixel(x, $0)) }.count >= 4 * buffer.height
        }
        guard var leftFrame = stride(from: x0 + reach, through: x0 - reach, by: -1).first(where: { isFrame($0) && isFrame($0 - 1) }),
              var rightFrame = ((x1 - reach)...(x1 + reach)).first(where: { isFrame($0) && isFrame($0 + 1) })
        else { return nil }
        while isFrame(leftFrame + 1) { leftFrame += 1 }
        while isFrame(rightFrame - 1) { rightFrame -= 1 }
        let left = leftFrame + 1, right = rightFrame
        guard right - left >= 10 else { return nil }

        // Rows: drop the frame rows above and below the bar.
        func isFrameRow(_ y: Int) -> Bool {
            5 * (left..<right).filter { isFrameGray(buffer.pixel($0, y)) }.count >= 4 * (right - left)
        }
        var top = 0, bottom = buffer.height
        while top < bottom && isFrameRow(top) { top += 1 }
        while bottom > top && isFrameRow(bottom - 1) { bottom -= 1 }
        let w = right - left, h = bottom - top
        guard h >= 1 else { return nil }
        func pixel(_ x: Int, _ y: Int) -> (UInt8, UInt8, UInt8) { buffer.pixel(left + x, top + y) }

        var end = 0
        var saturatedRows = [Int](repeating: 0, count: w)
        for x in 0..<w {
            saturatedRows[x] = (0..<h).filter { isSaturated(pixel(x, $0)) }.count
            if saturatedRows[x] > 0 { end = x + 1 }
        }
        // Fill: most columns mostly saturated (the text covers a few of them).
        let solid = saturatedRows[0..<end].filter { 4 * $0 >= h }.count
        guard 10 * solid >= 9 * end else { return nil }
        // Past the fill: mostly the dark gray background (the text is a small part of it).
        var dark = 0
        for x in end..<w {
            for y in 0..<h where max(pixel(x, y).0, pixel(x, y).1, pixel(x, y).2) < 60 { dark += 1 }
        }
        guard 10 * dark >= 7 * (w - end) * h else { return nil }

        let inside = CGRect(x: CGFloat(ox + left), y: CGFloat(oy + top), width: CGFloat(w), height: CGFloat(h))
        return (Double(end) / Double(w), inside)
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
