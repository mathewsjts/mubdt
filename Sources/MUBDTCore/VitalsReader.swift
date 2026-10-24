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

        let saturatedRows = (0..<w).map { x in (0..<h).filter { isSaturated(pixel(x, $0)) }.count }
        // Fill: most columns mostly saturated (the text covers a few of them).
        func isSolid(_ run: Range<Int>) -> Bool {
            10 * saturatedRows[run].filter { 4 * $0 >= h }.count >= 9 * run.count
        }
        // The fill starts at one end of the bar: the left one for HP, the right one for Mana.
        let first = saturatedRows.firstIndex { $0 > 0 } ?? 0
        let end = (saturatedRows.lastIndex { $0 > 0 } ?? -1) + 1
        guard let fill = [0..<end, first..<w].first(where: isSolid) else { return nil }
        // Out of the fill: mostly the dark gray background (the text is a small part of it).
        var dark = 0
        for x in 0..<w where !fill.contains(x) {
            for y in 0..<h where max(pixel(x, y).0, pixel(x, y).1, pixel(x, y).2) < 60 { dark += 1 }
        }
        guard 10 * dark >= 7 * (w - fill.count) * h else { return nil }

        let inside = CGRect(x: CGFloat(ox + left), y: CGFloat(oy + top), width: CGFloat(w), height: CGFloat(h))
        return (Double(fill.count) / Double(w), inside)
    }

    /// The bars are drawn side by side near the top of the window: HP on the left, Mana on the
    /// right, same height and width, separated by a gray frame. The HP fills from the left end of
    /// its bar and the Mana from the right one, so the search starts at the left edge of a band of
    /// fill: the Mana's blue first, then, with no Mana (no blue at all), the HP's, which is never
    /// empty in game and starts at the left end of its bar. Other blue or
    /// saturated bands (side panel widgets, the macOS menu bar) don't make two twin bars that read.
    static func findAreas(image: CGImage) -> VitalsAreas? {
        let searchHeight = min(image.height, max(300, image.height / 3))
        guard image.width >= 100, searchHeight >= 6,
              let buffer = RGBABuffer(image: image, crop: CGRect(x: 0, y: 0, width: image.width, height: searchHeight), rawColors: true)
        else { return nil }
        func reads(_ areas: VitalsAreas?) -> VitalsAreas? {
            guard let areas, let hp = measure(image: image, around: areas.hp), hp.fill > 0,
                  measure(image: image, around: areas.mana) != nil
            else { return nil }
            return areas
        }
        return firstBand(in: buffer, matching: isManaBlue) { edge, rows in
            reads(BarsBand(rows: rows, buffer: buffer).bars(manaEdge: edge))
        } ?? firstBand(in: buffer, matching: isSaturated) { edge, rows in
            reads(BarsBand(rows: rows, buffer: buffer).bars(hpEdge: edge))
        }
    }

    /// Tries `bars` at the left edge of each horizontal band of pixels that match (at least 5 in a
    /// row, the one before not), with the rows the band covers there; the first areas found win.
    static func firstBand(
        in buffer: RGBABuffer,
        matching matches: ((UInt8, UInt8, UInt8)) -> Bool,
        _ bars: (_ edge: Int, _ rows: ClosedRange<Int>) -> VitalsAreas?
    ) -> VitalsAreas? {
        let w = buffer.width, h = buffer.height
        var mask = [Bool](repeating: false, count: w * h)
        for y in 0..<h {
            for x in 0..<w { mask[y * w + x] = matches(buffer.pixel(x, y)) }
        }
        func isIn(_ x: Int, _ y: Int) -> Bool { x >= 0 && x < w && y >= 0 && y < h && mask[y * w + x] }

        var tried = Set<Int>()
        for y in 0..<h {
            for x in 0..<(w - 4) where isIn(x, y) && !isIn(x - 1, y) && (1...4).allSatisfy({ isIn(x + $0, y) }) {
                // Rows of the band: matching just right of the edge, around this row.
                var top = y, bottom = y
                while isIn(x + 2, top - 1) { top -= 1 }
                while isIn(x + 2, bottom + 1) { bottom += 1 }
                guard tried.insert(top * w + x).inserted else { continue }
                if let areas = bars(x, top...bottom) { return areas }
            }
        }
        return nil
    }

    /// The rows of a band of fill, where the frames around and between the bars are looked for.
    struct BarsBand {
        let rows: ClosedRange<Int>
        let buffer: RGBABuffer

        /// The Mana bar whose fill starts at `manaEdge`, with its twin HP bar to the left.
        func bars(manaEdge: Int) -> VitalsAreas? {
            guard plausible,
                  let manaRight = inside(from: manaEdge, step: 1),
                  let manaLeft = inside(from: manaRight, step: -1),
                  let hpRight = acrossFrame(from: manaLeft - 1, step: -1),
                  let hpLeft = inside(from: hpRight, step: -1)
            else { return nil }
            return twins(hp: hpLeft...hpRight, mana: manaLeft...manaRight)
        }

        /// The HP bar starting at `hpEdge`, with its twin Mana bar to the right.
        func bars(hpEdge: Int) -> VitalsAreas? {
            guard plausible,
                  let hpLeft = inside(from: hpEdge - 1, step: -1, limit: 4),
                  let hpRight = inside(from: hpEdge, step: 1),
                  let manaLeft = acrossFrame(from: hpRight + 1, step: 1),
                  let manaRight = inside(from: manaLeft, step: 1)
            else { return nil }
            return twins(hp: hpLeft...hpRight, mana: manaLeft...manaRight)
        }

        private var plausible: Bool { (6...80).contains(rows.count) }

        /// Both bars, when they are as wide as each other.
        private func twins(hp: ClosedRange<Int>, mana: ClosedRange<Int>) -> VitalsAreas? {
            guard mana.count >= 60, abs(hp.count - mana.count) <= max(4, mana.count / 100) else { return nil }
            let y = CGFloat(rows.lowerBound), height = CGFloat(rows.count)
            return VitalsAreas(
                hp: CGRect(x: CGFloat(hp.lowerBound), y: y, width: CGFloat(hp.count), height: height),
                mana: CGRect(x: CGFloat(mana.lowerBound), y: y, width: CGFloat(mana.count), height: height)
            )
        }

        /// A frame column is mid gray from top to bottom of the band. Text and fill never are.
        private func isFrame(_ x: Int) -> Bool {
            guard x >= 0, x < buffer.width else { return true }
            let gray = rows.filter { isFrameGray(buffer.pixel(x, $0)) }.count
            return Double(gray) >= 0.8 * Double(rows.count)
        }

        /// Last inside column before the frame, walking from `start` by `step`.
        private func inside(from start: Int, step: Int, limit: Int = .max) -> Int? {
            var x = start, steps = 0
            while !(0..<4).allSatisfy({ isFrame(x + $0 * step) }) {
                x += step
                steps += 1
                if x < 0 || x >= buffer.width || steps > limit { return nil }
            }
            return x - step
        }

        /// First column of the next bar, crossing the frame between the bars that starts at
        /// `start`, walking by `step`.
        private func acrossFrame(from start: Int, step: Int) -> Int? {
            var x = start, width = 0
            while x >= 0 && x < buffer.width && isFrame(x) {
                x += step
                width += 1
                if width > 60 { return nil }
            }
            guard width >= 4, x > 0, x < buffer.width else { return nil }
            return x
        }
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
