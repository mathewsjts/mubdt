import CoreGraphics
import Foundation

/// One Criatura in the Battle List.
public struct BattleListEntry: Equatable, Sendable {
    /// Where to click to attack it: the icon, the name and the HP bar, in captured window pixels.
    public var rect: CGRect
    /// HP from 0 to 1, read from the bar under the name.
    public var hp: Double
    /// Marked as the Alvo: a red frame around the icon. A black frame is the mouse over it.
    public var isAlvo: Bool

    public init(rect: CGRect, hp: Double, isAlvo: Bool) {
        self.rect = rect
        self.hp = hp
        self.isAlvo = isAlvo
    }
}

/// The Battle List read from the window: an empty list is a reading too (no Criatura around).
public struct BattleListReading: Equatable, Sendable {
    /// In the order shown in the Battle List, top first.
    public var entries: [BattleListEntry]
    /// Where the Battle List was read, in captured window pixels. When found by its header, from
    /// the header down to the bottom of the window, so that it still covers the entries that
    /// show up later when given back to the reader.
    public var area: CGRect

    public init(entries: [BattleListEntry], area: CGRect) {
        self.entries = entries
        self.area = area
    }

    /// The entry marked as the Alvo, if any.
    public var alvo: BattleListEntry? { entries.first(where: \.isAlvo) }
}

public enum BattleListReader {
    /// - Parameters:
    ///   - image: the whole client window.
    ///   - area: the Battle List, already known (selected by hand or found in a previous frame);
    ///     found anywhere in the window by its "Battle List" header when nil. Inside an area
    ///     without the header, the entries are read from the top of the area.
    /// - Returns: nil when there is no Battle List: no header in the window, or an area outside it.
    public static func read(image: CGImage, area: CGRect? = nil) -> BattleListReading? {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let region = (area?.integral ?? bounds).intersection(bounds)
        guard !region.isNull, region.width >= 20, region.height >= 8,
              let buffer = RGBABuffer(image: image, crop: region, rawColors: true)
        else { return nil }
        let ox = region.minX, oy = region.minY
        let header = Header.find(in: buffer)
        guard header != nil || area != nil else { return nil }
        let window = header?.window(in: buffer) ?? CGRect(x: 0, y: 0, width: buffer.width, height: buffer.height)
        // Below the title: the filter buttons (up to two rows of them, or hidden), then the entries.
        let list = header.map { window.divided(atDistance: CGFloat(Header.rows * $0.scale), from: .minYEdge).remainder } ?? window
        var bars = Bar.find(in: buffer, within: list)
        // The first entry is right below the buttons: bars much further down are in another window
        // (an empty Battle List above the Party, say).
        if let header, let first = bars.first, first.minY > Int(list.minY) + 100 * header.scale { bars = [] }
        let entries = Bar.column(bars).map { bar in
            BattleListEntry(
                rect: bar.entryRect.offsetBy(dx: ox, dy: oy),
                hp: bar.hp,
                isAlvo: bar.hasRedIcon(in: buffer)
            )
        }
        return BattleListReading(entries: entries, area: window.offsetBy(dx: ox, dy: oy))
    }

    /// Whether the "Battle List" header is still at the top of `area`, a Battle List found by its
    /// header in an earlier frame. Once the window is moved, the area left behind reads as an
    /// empty list: it has to be found again instead.
    static func hasHeader(image: CGImage, atTopOf area: CGRect) -> Bool {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let top = CGRect(x: area.minX, y: area.minY, width: area.width, height: CGFloat(Header.rows * 3)).integral.intersection(bounds)
        guard !top.isNull, let buffer = RGBABuffer(image: image, crop: top, rawColors: true) else { return false }
        return Header.find(in: buffer) != nil
    }

    /// The HP bar under the name of an entry: a black frame around the fill, which starts at the
    /// left end, and the dark gray empty part.
    struct Bar {
        /// The black frame, in buffer pixels (inclusive).
        var minX, minY, maxX, maxY: Int
        var hp: Double

        var height: Int { maxY - minY + 1 }

        /// The entry the bar belongs to: the icon on its left (as high as the entry, about 4.2
        /// times the bar), then the name above the bar.
        var entryRect: CGRect {
            let side = (Double(height) * 4.2).rounded()
            let left = Double(minX) - (Double(height) * 4.5).rounded()
            return CGRect(x: left, y: Double(maxY + 1) - side, width: Double(maxX + 1) - left, height: side)
        }

        /// The Alvo has a red frame around its icon: a red column on each side of it, most of
        /// the icon high.
        func hasRedIcon(in buffer: RGBABuffer) -> Bool {
            let icon = entryRect.intersection(CGRect(x: 0, y: 0, width: buffer.width, height: buffer.height))
            guard !icon.isNull else { return false }
            let x0 = Int(icon.minX), x1 = min(Int(icon.maxX), minX), y0 = Int(icon.minY), y1 = Int(icon.maxY)
            guard x1 - x0 >= 4, y1 - y0 >= 4 else { return false }
            let red = (x0..<x1).filter { x in
                5 * (y0..<y1).filter { isRed(buffer.pixel(x, $0)) }.count >= 4 * (y1 - y0)
            }
            let mid = (x0 + x1) / 2
            return red.contains { $0 < mid } && red.contains { $0 >= mid }
        }

        /// The bars of consecutive entries, top first: from the first bar, those as wide and at
        /// the same place, one below the other at the steady pitch of the entries (about 4.4 times
        /// the bar), up to the first empty place.
        static func column(_ bars: [Bar]) -> [Bar] {
            guard let first = bars.first else { return [] }
            var column = [first]
            for bar in bars.dropFirst() {
                let last = column[column.count - 1]
                let pitch = Double(bar.minY - last.minY) / Double(first.height)
                guard abs(bar.minX - first.minX) <= 2, abs(bar.maxX - first.maxX) <= 2, (4.0...4.8).contains(pitch)
                else { break }
                column.append(bar)
            }
            return column
        }

        /// Every bar inside `rect`, top to bottom.
        static func find(in buffer: RGBABuffer, within rect: CGRect) -> [Bar] {
            let rect = rect.integral.intersection(CGRect(x: 0, y: 0, width: buffer.width, height: buffer.height))
            guard !rect.isNull else { return [] }
            let xs = Int(rect.minX)..<Int(rect.maxX), ys = Int(rect.minY)..<Int(rect.maxY)
            func isBlack(_ x: Int, _ y: Int) -> Bool { let p = buffer.pixel(x, y); return max(p.0, p.1, p.2) <= 40 }

            // Black lines: runs of black pixels at least 30 wide, per row.
            var lines: [Int: [ClosedRange<Int>]] = [:]
            for y in ys {
                var x = xs.lowerBound
                while x < xs.upperBound {
                    guard isBlack(x, y) else { x += 1; continue }
                    let start = x
                    while x < xs.upperBound && isBlack(x, y) { x += 1 }
                    if x - start >= 30 { lines[y, default: []].append(start...(x - 1)) }
                }
            }
            func hasLine(_ y: Int, like run: ClosedRange<Int>) -> Bool {
                lines[y]?.contains { abs($0.lowerBound - run.lowerBound) <= 2 && abs($0.upperBound - run.upperBound) <= 2 } ?? false
            }

            var bars: [Bar] = []
            for y in ys {
                for run in lines[y] ?? [] where !hasLine(y - 1, like: run) {
                    // Top of the frame, then the inside (closed by black on both ends), then the
                    // bottom of the frame: a bar is at least 8 times wider than high.
                    let limit = y + run.count / 8
                    var inner = y
                    while inner < limit && hasLine(inner + 1, like: run) { inner += 1 }
                    var bottom = inner + 1
                    while bottom <= limit && bottom < ys.upperBound && !hasLine(bottom, like: run)
                        && isBlack(run.lowerBound, bottom) && isBlack(run.upperBound, bottom) { bottom += 1 }
                    guard bottom <= limit, bottom < ys.upperBound, hasLine(bottom, like: run), bottom - inner >= 3 else { continue }
                    while hasLine(bottom + 1, like: run) { bottom += 1 }
                    guard let hp = measure(buffer, row: (y + bottom) / 2, from: run.lowerBound, to: run.upperBound) else { continue }
                    bars.append(Bar(minX: run.lowerBound, minY: y, maxX: run.upperBound, maxY: bottom, hp: hp))
                }
            }
            return bars
        }

        /// The fill along the middle row of a bar, between the black ends of the frame: saturated
        /// (green, yellow or red, by HP) from the left end, dark gray after it. nil when the row
        /// isn't a bar, or the fill is empty (a Criatura with no HP isn't listed).
        static func measure(_ buffer: RGBABuffer, row y: Int, from x0: Int, to x1: Int) -> Double? {
            func black(_ x: Int) -> Bool { let p = buffer.pixel(x, y); return max(p.0, p.1, p.2) <= 40 }
            var left = x0, right = x1
            while left < right && black(left) { left += 1 }
            while right > left && black(right) { right -= 1 }
            let width = right - left + 1
            guard width >= 20 else { return nil }
            let saturated = (left...right).map { VitalsReader.isSaturated(buffer.pixel($0, y)) }
            guard let last = saturated.lastIndex(of: true) else { return nil }
            let fill = last + 1
            let darkGray = saturated[fill...].indices.filter { i in
                let p = buffer.pixel(left + i, y)
                return !saturated[i] && (30...120).contains(max(p.0, p.1, p.2))
            }.count
            guard 10 * saturated[..<fill].filter({ $0 }).count >= 9 * fill,
                  10 * darkGray >= 9 * (width - fill)
            else { return nil }
            return Double(fill) / Double(width)
        }
    }

    /// Red dominating: the Alvo's frame is about (202, 10, 10), and about (202, 106, 106) while
    /// the mouse is over the entry (Tibia lightens it); the hover frame alone is gray.
    static func isRed(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        let r = Int(p.0), g = Int(p.1), b = Int(p.2)
        return r >= 150 && r - g >= 60 && r - b >= 60
    }

    /// The "Battle List" title in the window header, drawn in the client's bitmap font: each font
    /// pixel is `scale` × `scale` window pixels (2 on Retina).
    struct Header {
        /// Top-left corner of `template`, in buffer pixels.
        var x, y: Int
        var scale: Int

        /// The title in font pixels, with a margin of background around it: `#` light gray
        /// text, `.` dark background, blank for the anti-aliased edges, which aren't checked.
        static let template = [
            "..................................................................",
            "...........................##.....................................",
            "..#####..........##...##...##.............##.....##........##.....",
            "..##..##.........##.. ##...##.............##...............##.....",
            "..##..##...####.##########.##...####......##.....##...#########...",
            "..##### ..... ## ##...##...##..##  ##.....##.....##..## ...##.....",
            "..## .##...#####.##...##...##..######.....##.....##..####..##.....",
            "..##..##..##..##.##...##...##..## ........##.....##...####.##.....",
            "..##..##..## .##.##...##...##..## ..#.....##.....##.... ##.##.....",
            "..#####....#####..###..###.##...####......######.##..####...###...",
            "..................................................................",
        ].map { Array($0) }

        static let rows = template.count
        static let cols = template[0].count

        /// Font pixels that must be text (`true`) or background (`false`), the first few spread
        /// over the title so that most places are turned down after a handful of checks.
        static let cells: [(col: Int, row: Int, text: Bool)] = {
            var all: [(col: Int, row: Int, text: Bool)] = []
            for (row, line) in template.enumerated() {
                for (col, c) in line.enumerated() where c != " " { all.append((col, row, c == "#")) }
            }
            let first = [(2, 2), (2, 9), (17, 6), (28, 1), (43, 9), (60, 2), (0, 0), (1, 5)]
            let lead = first.compactMap { p in all.first { $0.col == p.0 && $0.row == p.1 } }
            return lead + all.filter { c in !first.contains { $0.0 == c.col && $0.1 == c.row } }
        }()

        /// The first header found, top to bottom, at any whole scale up to 3.
        static func find(in buffer: RGBABuffer) -> Header? {
            let w = buffer.width, h = buffer.height
            // Brightness of the gray text; saturated pixels (icons) never count as text.
            var light = [UInt8](repeating: 0, count: w * h)
            for y in 0..<h {
                for x in 0..<w {
                    let p = buffer.pixel(x, y)
                    if !VitalsReader.isSaturated(p) { light[y * w + x] = max(p.0, p.1, p.2) }
                }
            }
            for scale in 1...3 {
                let spanX = cols * scale, spanY = rows * scale
                guard w >= spanX, h >= spanY else { continue }
                let budget = cells.count / 25
                for y in 0...(h - spanY) {
                    for x in 0...(w - spanX) {
                        var misses = 0
                        for (k, cell) in cells.enumerated() {
                            var sum = 0
                            let x0 = x + cell.col * scale, y0 = y + cell.row * scale
                            for dy in 0..<scale {
                                for dx in 0..<scale { sum += Int(light[(y0 + dy) * w + x0 + dx]) }
                            }
                            let value = sum / (scale * scale)
                            if (value >= 128) != cell.text {
                                misses += 1
                                // The first cells must all match.
                                if k < 8 || misses > budget { break }
                            }
                            if k == cells.count - 1 { return Header(x: x, y: y, scale: scale) }
                        }
                    }
                }
            }
            return nil
        }

        /// Where the Battle List can be, in buffer pixels: from the header down to the bottom
        /// of the buffer, as wide as the window around the title.
        func window(in buffer: RGBABuffer) -> CGRect {
            let left = max(0, x - 20 * scale), right = min(buffer.width, x + 150 * scale)
            return CGRect(x: left, y: y, width: right - left, height: buffer.height - y)
        }
    }
}
