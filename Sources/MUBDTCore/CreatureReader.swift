import CoreGraphics
import Foundation

/// A sqm of the Área do jogo counted from the character's: `dx` grows to the east, `dy` to the
/// south. The character stands on (0, 0), the center of the 15×11 sqm on screen.
public struct SqmOffset: Hashable, Sendable, CustomStringConvertible {
    public var dx: Int
    public var dy: Int

    public init(dx: Int, dy: Int) {
        self.dx = dx
        self.dy = dy
    }

    public static let character = SqmOffset(dx: 0, dy: 0)

    public var description: String { "(\(dx), \(dy))" }

    /// Steps between the two sqm, diagonals counting one (like `Position.chebyshev`); from the
    /// character, how far away the sqm is.
    public func chebyshev(to other: SqmOffset) -> Int {
        max(abs(dx - other.dx), abs(dy - other.dy))
    }

    /// Order of the readings: nearest to the character first, then top to bottom, left to right.
    static func nearestFirst(_ a: SqmOffset, _ b: SqmOffset) -> Bool {
        (a.chebyshev(to: .character), a.dy, a.dx) < (b.chebyshev(to: .character), b.dy, b.dx)
    }
}

/// The Área do jogo, 15×11 sqm, in captured window pixels.
struct GameGrid {
    static let columns = 15, rows = 11

    let area: CGRect
    /// Width and height of a sqm.
    var tile: Double { area.width / Double(Self.columns) }

    /// The sqm under `point` (window pixels).
    func sqm(at point: CGPoint) -> SqmOffset {
        let tileH = area.height / Double(Self.rows)
        return SqmOffset(
            dx: Int(floor((point.x - area.minX) / tile)) - Self.columns / 2,
            dy: Int(floor((point.y - area.minY) / tileH)) - Self.rows / 2
        )
    }

    /// The center of `sqm` (window pixels).
    func center(of sqm: SqmOffset) -> CGPoint {
        let tileH = area.height / Double(Self.rows)
        return CGPoint(
            x: area.minX + (Double(sqm.dx + Self.columns / 2) + 0.5) * tile,
            y: area.minY + (Double(sqm.dy + Self.rows / 2) + 0.5) * tileH
        )
    }

    /// The part of the Área do jogo inside `image`, as a buffer, with its origin in the window.
    func buffer(of image: CGImage) -> (buffer: RGBABuffer, origin: CGPoint)? {
        let visible = area.integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard area.width >= Double(Self.columns), area.height >= Double(Self.rows),
              !visible.isNull, visible.width >= 1, visible.height >= 1,
              let buffer = RGBABuffer(image: image, crop: visible, rawColors: true)
        else { return nil }
        return (buffer, visible.origin)
    }
}

/// The Criaturas seen in the Área do jogo.
public struct CreatureReading: Equatable, Sendable {
    /// One per HP bar on screen, nearest first; the character's own bar is left out.
    public var creatures: [SqmOffset]
    /// The Alvo, marked by a red square around it; nil when no Criatura is marked.
    public var alvo: SqmOffset?

    public init(creatures: [SqmOffset], alvo: SqmOffset?) {
        self.creatures = creatures
        self.alvo = alvo
    }
}

public enum CreatureReader {
    /// - Parameters:
    ///   - image: the whole client window.
    ///   - gameArea: the Área do jogo (15×11 sqm), in captured window pixels. It may reach out of
    ///     the image; only the part inside is read.
    /// - Returns: nil when the Área do jogo isn't in the image.
    public static func read(image: CGImage, gameArea: CGRect) -> CreatureReading? {
        let grid = GameGrid(area: gameArea)
        guard let (buffer, origin) = grid.buffer(of: image) else { return nil }
        let bars = HealthBar.find(in: buffer)
        let mana = bars.filter(\.isMana)
        // The character's HP bar is the one with its Mana bar right under it.
        let health = bars.filter { bar in
            !bar.isMana && !mana.contains { abs($0.minX - bar.minX) <= 3 && (0...bar.height).contains($0.minY - bar.maxY) }
        }

        let tile = grid.tile
        func window(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: origin.x + x, y: origin.y + y) }
        var found: [(sqm: SqmOffset, square: Double)] = []
        for bar in health {
            // The bar is centered over the Criatura, which is drawn a quarter of a sqm up and to
            // the left of its sqm, and ends about 3/4 of a sqm above the center of the sqm.
            let sqm = grid.sqm(at: window(bar.midX + tile / 4, bar.bottom + 0.766 * tile))
            // No Criatura shares the character's sqm.
            guard sqm != .character else { continue }
            let square = AlvoSquare.score(in: buffer, center: (bar.midX, bar.bottom + 0.516 * tile), tile: tile)
            found.append((sqm, square))
        }
        let creatures = found.map(\.sqm).sorted(by: SqmOffset.nearestFirst)
        let alvo = found.filter { $0.square > 0 }.max { $0.square < $1.square }?.sqm
        return CreatureReading(creatures: creatures, alvo: alvo)
    }
}

/// An HP bar drawn above a Criatura (or the character's HP and Mana bars): a black frame around
/// a flat fill that starts at the left end, then black where the HP is missing. Its color goes
/// green, yellow, red as the HP drops, and lighting darkens it, so the bar is found by its shape:
/// a run of one flat color whose two lower channels are equal (green, yellow, red and the Mana's
/// blue all are) fading to the dark frame above, below and to the left, much wider than tall.
/// The game area is scaled up smoothly, so the frame blends into the fill over a few pixels.
struct HealthBar: Equatable {
    /// The frame, in buffer pixels.
    var minX, maxX, minY, maxY: Int
    var fill: (UInt8, UInt8, UInt8)

    var height: Int { maxY - minY + 1 }
    var midX: Double { Double(minX + maxX + 1) / 2 }
    /// The bottom edge of the frame.
    var bottom: Double { Double(maxY) + 0.5 }
    var isMana: Bool { VitalsReader.isManaBlue(fill) }

    static func == (a: HealthBar, b: HealthBar) -> Bool {
        (a.minX, a.maxX, a.minY, a.maxY) == (b.minX, b.maxX, b.minY, b.maxY)
    }

    static func find(in buffer: RGBABuffer) -> [HealthBar] {
        var bars: [HealthBar] = []
        for y in 0..<buffer.height {
            var x = 0
            while x < buffer.width {
                let color = buffer.pixel(x, y)
                var end = x + 1
                while end < buffer.width && isSame(buffer.pixel(end, y), color) { end += 1 }
                defer { x = end }
                guard end - x >= 2, isFill(color),
                      let bar = bar(in: buffer, fill: color, run: x..<end, y: y),
                      !bars.contains(where: { abs($0.minX - bar.minX) <= 2 && abs($0.minY - bar.minY) <= 2 })
                else { continue }
                bars.append(bar)
            }
        }
        return bars
    }

    /// The bar whose fill holds the flat `run` of row `y`, if its frame is around it.
    private static func bar(in buffer: RGBABuffer, fill: (UInt8, UInt8, UInt8), run: Range<Int>, y: Int) -> HealthBar? {
        func pixel(_ x: Int, _ y: Int) -> (UInt8, UInt8, UInt8)? {
            x >= 0 && x < buffer.width && y >= 0 && y < buffer.height ? buffer.pixel(x, y) : nil
        }
        /// Steps from (x, y) by (dx, dy) through darker shades of the fill to the frame.
        func toFrame(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Int? {
            for k in 1...4 {
                guard let p = pixel(x + k * dx, y + k * dy) else { return nil }
                if isFrame(p) { return k }
                if !isShade(p, of: fill) { return nil }
            }
            return nil
        }
        let mid = (run.lowerBound + run.upperBound) / 2
        guard let up = toFrame(mid, y, 0, -1), let down = toFrame(mid, y, 0, 1),
              let left = toFrame(run.lowerBound, y, -1, 0),
              let fade = toFrame(run.upperBound - 1, y, 1, 0)
        else { return nil }
        let minY = y - up, maxY = y + down, minX = run.lowerBound - left
        // Past the fill: black where the HP is missing, up to the right side of the frame.
        var maxX = run.upperBound - 1 + fade
        while let p = pixel(maxX + 1, y), isBlack(p) { maxX += 1 }
        if let p = pixel(maxX + 1, y), isFrame(p) { maxX += 1 }

        let height = maxY - minY + 1, width = maxX - minX + 1
        guard (4...16).contains(height), width >= 7 * height, width <= 20 * height else { return nil }
        // The frame runs along the whole bar above and below the fill.
        for row in [minY, maxY] {
            let dark = (minX...maxX).filter { pixel($0, row).map(isFrame) ?? false }.count
            guard 10 * dark >= 8 * width else { return nil }
        }
        return HealthBar(minX: minX, maxX: maxX, minY: minY, maxY: maxY, fill: fill)
    }

    /// A bar color: saturated, not too dark, with its two lower channels equal (pure green,
    /// light green, yellow, red, dark red, the Mana's blue), darkened or not.
    static func isFill(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        let r = Int(p.0), g = Int(p.1), b = Int(p.2)
        let channels = [r, g, b].sorted()
        return channels[2] > 0x30 && channels[2] - channels[0] >= 16
            && (abs(r - g) <= 3 || abs(g - b) <= 3 || abs(r - b) <= 3)
    }

    static func isSame(_ p: (UInt8, UInt8, UInt8), _ q: (UInt8, UInt8, UInt8)) -> Bool {
        abs(Int(p.0) - Int(q.0)) <= 2 && abs(Int(p.1) - Int(q.1)) <= 2 && abs(Int(p.2) - Int(q.2)) <= 2
    }

    /// No channel brighter than in `fill`: the fill blending into the black frame.
    static func isShade(_ p: (UInt8, UInt8, UInt8), of fill: (UInt8, UInt8, UInt8)) -> Bool {
        Int(p.0) <= Int(fill.0) + 2 && Int(p.1) <= Int(fill.1) + 2 && Int(p.2) <= Int(fill.2) + 2
    }

    static func isFrame(_ p: (UInt8, UInt8, UInt8)) -> Bool { max(p.0, p.1, p.2) <= 0x30 }

    static func isBlack(_ p: (UInt8, UInt8, UInt8)) -> Bool { max(p.0, p.1, p.2) <= 8 }
}

/// The red square the client draws around the Alvo, a sqm wide, centered on the Criatura as drawn
/// (a quarter of a sqm up and to the left of its sqm). The black square of the mouse hover is
/// another color and doesn't count. The Criatura and its neighbors cover parts of the square.
enum AlvoSquare {
    /// How much of a red square there is around `center` (buffer pixels): the sum, over the four
    /// sides with at least 40% of their middle in red, of that share. 0 with fewer than three
    /// such sides: an Alvo next to a Criatura shows one or two of its sides around it.
    static func score(in buffer: RGBABuffer, center: (x: Double, y: Double), tile: Double) -> Double {
        let half = 0.47 * tile, reach = Int(0.08 * tile), length = Int(0.33 * tile)
        let cx = Int(center.x), cy = Int(center.y)
        /// The reddest line of a side, along its middle, near where it should be.
        func side(vertical: Bool, at position: Double) -> Double {
            var best = 0.0
            for offset in -reach...reach {
                var red = 0, count = 0
                for k in -length...length {
                    let x = vertical ? Int(position) + offset : cx + k
                    let y = vertical ? cy + k : Int(position) + offset
                    guard x >= 0, x < buffer.width, y >= 0, y < buffer.height else { continue }
                    count += 1
                    if isRed(buffer.pixel(x, y)) { red += 1 }
                }
                if count > 0 { best = max(best, Double(red) / Double(count)) }
            }
            return best
        }
        let sides = [
            side(vertical: true, at: center.x - half), side(vertical: true, at: center.x + half),
            side(vertical: false, at: center.y - half), side(vertical: false, at: center.y + half),
        ].filter { $0 >= 0.4 }
        return sides.count >= 3 ? sides.reduce(0, +) : 0
    }

    /// The square's red, darkened by lighting down to about (64, 0, 0).
    static func isRed(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        p.0 >= 0x30 && 3 * Int(p.1) <= Int(p.0) && 3 * Int(p.2) <= Int(p.0)
    }
}
