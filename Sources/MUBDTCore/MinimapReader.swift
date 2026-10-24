import CoreGraphics
import Foundation

/// The in-game minimap reduced to one palette index per tile.
public struct MinimapGrid: Sendable {
    public var cols: Int
    public var rows: Int
    public var tiles: [UInt8]
    /// Tile under the player's white cross.
    public var playerCol: Int
    public var playerRow: Int
    /// Size of one tile in captured pixels.
    public var tileSize: Double
    /// Pixel (in the captured window image) where tile (0, 0) starts.
    public var origin: CGPoint

    public func tile(_ c: Int, _ r: Int) -> UInt8 {
        guard c >= 0, r >= 0, c < cols, r < rows else { return unknownColor }
        return tiles[r * cols + c]
    }

    public var knownCount: Int { tiles.reduce(0) { $0 + ($1 == unknownColor ? 0 : 1) } }

    /// Whether a tile offset from the player is on the minimap, keeping `margin` tiles from the border.
    public func isVisible(dx: Int, dy: Int, margin: Int) -> Bool {
        let c = playerCol + dx, r = playerRow + dy
        return c >= margin && r >= margin && c < cols - margin && r < rows - margin
    }

    /// Center of a tile offset from the player, in captured window pixels.
    public func pixelCenter(dx: Int, dy: Int) -> CGPoint {
        CGPoint(
            x: origin.x + (Double(playerCol + dx) + 0.5) * tileSize,
            y: origin.y + (Double(playerRow + dy) + 0.5) * tileSize
        )
    }
}

public enum MinimapReader {
    /// Squared RGB distance under which a pixel counts as a pure palette color. The client
    /// smooths the minimap when scaling, so tile borders get blended colors that are ignored.
    static let pureDistance = 3 * 14 * 14

    /// - Parameters:
    ///   - crop: minimap area in image pixels.
    ///   - tileSize: forced pixels per tile; detected when nil.
    ///   - sizeHint: tile size found in the previous frame, checked first to save work.
    ///   - playerOffset: manual correction of the detected player tile.
    public static func read(image: CGImage, crop: CGRect, palette: Palette, tileSize: Double? = nil, sizeHint: Double? = nil, playerOffset: (Int, Int) = (0, 0)) -> MinimapGrid? {
        let crop = crop.integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard crop.width >= 16, crop.height >= 16, let buffer = RGBABuffer(image: image, crop: crop, rawColors: true) else { return nil }
        let w = buffer.width, h = buffer.height

        var indices = [UInt8](repeating: unknownColor, count: w * h)
        var pure = [Bool](repeating: false, count: w * h)
        var whites = [Bool](repeating: false, count: w * h)
        var cache: [UInt32: (UInt8, Bool)] = [:]
        for y in 0..<h {
            for x in 0..<w {
                let (r, g, b) = buffer.pixel(x, y)
                let key = UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b)
                let entry: (UInt8, Bool)
                if let cached = cache[key] { entry = cached } else {
                    let (index, distance) = palette.nearestWithDistance(r: r, g: g, b: b)
                    entry = (index, distance <= pureDistance)
                    cache[key] = entry
                }
                let i = y * w + x
                indices[i] = entry.0
                pure[i] = entry.1
                whites[i] = r > 235 && g > 235 && b > 235
            }
        }

        let xs = boundaries(indices: indices, pure: pure, width: w, height: h, horizontal: true)
        let ys = boundaries(indices: indices, pure: pure, width: w, height: h, horizontal: false)
        let size: Double
        if let tileSize, tileSize > 0 {
            size = tileSize
        } else if let detected = detectTileSize(xs: xs, ys: ys, hint: sizeHint) {
            size = detected
        } else {
            return nil
        }
        let ox = phase(xs, period: size), oy = phase(ys, period: size)

        let cols = Int((Double(w) - ox) / size), rows = Int((Double(h) - oy) / size)
        guard cols >= 8, rows >= 8 else { return nil }
        var tiles = [UInt8](repeating: unknownColor, count: cols * rows)
        // Each tile takes the most common pure color inside it. Map mark icons and the player's
        // cross are drawn with other colors, so tiles they cover become unknown instead of wrong.
        var votes = [Int](repeating: 0, count: 256)
        for r in 0..<rows {
            for c in 0..<cols {
                let x0 = Int(ox + (Double(c) + 0.2) * size), x1 = max(x0, min(w - 1, Int(ox + (Double(c) + 0.8) * size)))
                let y0 = Int(oy + (Double(r) + 0.2) * size), y1 = max(y0, min(h - 1, Int(oy + (Double(r) + 0.8) * size)))
                var best = unknownColor, bestVotes = 0
                for y in y0...y1 {
                    for x in x0...x1 where pure[y * w + x] {
                        let color = Int(indices[y * w + x])
                        votes[color] += 1
                        if votes[color] > bestVotes {
                            bestVotes = votes[color]
                            best = UInt8(color)
                        }
                    }
                }
                for y in y0...y1 {
                    for x in x0...x1 { votes[Int(indices[y * w + x])] = 0 }
                }
                tiles[r * cols + c] = best
            }
        }

        // The player is under the white cross; when a map mark icon hides it, the player is
        // at the center of the minimap.
        let anchor = findCross(white: whites, width: w, height: h) ?? CGPoint(x: Double(w) / 2, y: Double(h) / 2)
        let cross = (Int(((anchor.x - ox) / size - 1e-6).rounded(.down)), Int(((anchor.y - oy) / size - 1e-6).rounded(.down)))
        return MinimapGrid(
            cols: cols, rows: rows, tiles: tiles,
            playerCol: cross.0 + playerOffset.0, playerRow: cross.1 + playerOffset.1,
            tileSize: size,
            origin: CGPoint(x: crop.minX + ox, y: crop.minY + oy)
        )
    }

    /// Shrinks or grows a rough selection to the minimap's map area: rows and columns made mostly
    /// of palette colors belong to the map, the stone frame around it does not.
    /// - Parameter around: rough selection in image pixels.
    public static func snapToMinimap(image: CGImage, around rough: CGRect, palette: Palette) -> CGRect? {
        // Wide enough that a small selection inside the minimap still reaches its borders.
        let margin = max(30, max(rough.width, rough.height))
        let area = rough.insetBy(dx: -margin, dy: -margin).integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard area.width >= 16, area.height >= 16, let buffer = RGBABuffer(image: image, crop: area, rawColors: true) else { return nil }
        let w = buffer.width, h = buffer.height
        var pure = [Bool](repeating: false, count: w * h)
        var cache: [UInt32: Bool] = [:]
        for y in 0..<h {
            for x in 0..<w {
                let (r, g, b) = buffer.pixel(x, y)
                let key = UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b)
                if let cached = cache[key] {
                    pure[y * w + x] = cached
                } else {
                    let isPure = palette.nearestWithDistance(r: r, g: g, b: b).distance <= pureDistance
                    cache[key] = isPure
                    pure[y * w + x] = isPure
                }
            }
        }

        let cx = Int(rough.midX - area.minX), cy = Int(rough.midY - area.minY)
        // Columns are judged only inside the rough rows and vice versa, so the UI around the
        // minimap (buttons, other panels) doesn't count.
        let roughRows = max(0, Int(rough.minY - area.minY))..<min(h, Int(rough.maxY - area.minY))
        let roughCols = max(0, Int(rough.minX - area.minX))..<min(w, Int(rough.maxX - area.minX))
        func columnFraction(_ x: Int) -> Double {
            Double(roughRows.filter { pure[$0 * w + x] }.count) / Double(max(1, roughRows.count))
        }
        func rowFraction(_ y: Int) -> Double {
            Double(roughCols.filter { pure[y * w + $0] }.count) / Double(max(1, roughCols.count))
        }
        // Inside the map a line can dip below the threshold (blended tile borders, map mark
        // icons) but never for more than 2 lines in a row; the frame is separated from the map
        // by a wider band of non-palette lines.
        func run(around center: Int, count: Int, fraction: (Int) -> Double) -> ClosedRange<Int>? {
            let values = (0..<count).map(fraction)
            let threshold = 0.4, maxGap = 2
            guard (0..<count).contains(center) else { return nil }
            func extend(from start: Int, step: Int) -> Int {
                var edge = start, gap = 0, i = start
                while i + step >= 0 && i + step < count {
                    i += step
                    if values[i] >= threshold {
                        edge = i
                        gap = 0
                    } else {
                        gap += 1
                        if gap > maxGap { break }
                    }
                }
                return edge
            }
            // Start from the nearest good line in case the center line crosses an icon.
            guard let seed = (0..<count).filter({ values[$0] >= threshold }).min(by: { abs($0 - center) < abs($1 - center) }),
                  abs(seed - center) <= 8
            else { return nil }
            return extend(from: seed, step: -1)...extend(from: seed, step: 1)
        }
        guard let xr = run(around: cx, count: w, fraction: columnFraction),
              let yr = run(around: cy, count: h, fraction: rowFraction),
              xr.count >= 16, yr.count >= 16
        else { return nil }
        return CGRect(x: area.minX + CGFloat(xr.lowerBound), y: area.minY + CGFloat(yr.lowerBound), width: CGFloat(xr.count), height: CGFloat(yr.count))
    }

    /// Positions (in pixels, fractional) where one pure color changes to another along rows or
    /// columns. Blended pixels in between are skipped and the border is placed in their middle.
    static func boundaries(indices: [UInt8], pure: [Bool], width w: Int, height h: Int, horizontal: Bool) -> [Double] {
        var out: [Double] = []
        let lines = horizontal ? h : w, length = horizontal ? w : h
        for line in 0..<lines {
            var lastPos = -100
            var lastColor: UInt8 = 0
            for pos in 0..<length {
                let i = horizontal ? line * w + pos : pos * w + line
                guard pure[i] else { continue }
                let color = indices[i]
                if pos - lastPos <= 3 && color != lastColor {
                    out.append(Double(lastPos + 1 + pos) / 2)
                }
                lastPos = pos
                lastColor = color
            }
        }
        if out.count > 3000 {
            let step = Double(out.count) / 3000
            out = (0..<3000).map { out[Int(Double($0) * step)] }
        }
        return out
    }

    /// How well the borders line up on a grid of the given period: 1 when every border is a
    /// multiple of `period` (plus a common offset), around 0 when they are scattered.
    static func coherence(_ positions: [Double], period: Double) -> Double {
        guard !positions.isEmpty else { return 0 }
        let k = 2 * Double.pi / period
        var s = 0.0, c = 0.0
        for p in positions {
            s += sin(k * p)
            c += cos(k * p)
        }
        return (s * s + c * c).squareRoot() / Double(positions.count)
    }

    /// Offset of the grid: where the borders fall modulo the period.
    static func phase(_ positions: [Double], period: Double) -> Double {
        let k = 2 * Double.pi / period
        var s = 0.0, c = 0.0
        for p in positions {
            s += sin(k * p)
            c += cos(k * p)
        }
        var offset = atan2(s, c) / k
        if offset < 0 { offset += period }
        return offset
    }

    /// Tile size in pixels, possibly fractional (zoomed minimap on a Retina screen). Divisors of
    /// the true size fit the borders just as well, so the largest well-fitting period wins.
    static func detectTileSize(xs: [Double], ys: [Double], hint: Double?) -> Double? {
        guard xs.count + ys.count >= 30 else { return nil }
        func score(_ p: Double) -> Double {
            (coherence(xs, period: p) * Double(xs.count) + coherence(ys, period: p) * Double(ys.count)) / Double(xs.count + ys.count)
        }
        func refine(_ center: Double, span: Double) -> (p: Double, score: Double) {
            var best = (p: center, score: score(center))
            for p in stride(from: max(1, center - span), through: center + span, by: 0.001) {
                let s = score(p)
                if s > best.score { best = (p, s) }
            }
            return best
        }

        if let hint {
            let refined = refine(hint, span: 0.02)
            if refined.score >= 0.6 { return refined.p }
        }

        let periods = Array(stride(from: 1.0, through: 12.0, by: 0.02))
        let scores = periods.map(score)
        guard let maxScore = scores.max(), maxScore >= 0.4 else { return nil }
        var chosen = periods[0]
        for i in periods.indices where scores[i] >= 0.8 * maxScore {
            let left = i > 0 ? scores[i - 1] : 0, right = i + 1 < scores.count ? scores[i + 1] : 0
            if scores[i] >= left && scores[i] >= right { chosen = periods[i] }
        }
        return refine(chosen, span: 0.03).p
    }

    /// Center (in crop pixels) of the player's white cross near the middle of the minimap. Snow
    /// is white too, so the blob must be plus shaped: about square, partly filled, empty corners.
    static func findCross(white: [Bool], width w: Int, height h: Int) -> CGPoint? {
        let radius = max(12, min(w, h) / 5)
        let cx = w / 2, cy = h / 2
        let xr = max(0, cx - radius)...min(w - 1, cx + radius), yr = max(0, cy - radius)...min(h - 1, cy + radius)
        func isWhite(_ x: Int, _ y: Int) -> Bool { xr.contains(x) && yr.contains(y) && white[y * w + x] }

        var seed: (Int, Int)?
        for y in yr {
            for x in xr where white[y * w + x] {
                if seed == nil || abs(x - cx) + abs(y - cy) < abs(seed!.0 - cx) + abs(seed!.1 - cy) { seed = (x, y) }
            }
        }
        guard let seed else { return nil }

        // Flood fill the blob around the seed.
        var stack = [seed]
        var seen = Set([seed.1 * w + seed.0])
        var minX = seed.0, maxX = seed.0, minY = seed.1, maxY = seed.1
        while let (x, y) = stack.popLast() {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            for (nx, ny) in [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)] where isWhite(nx, ny) && seen.insert(ny * w + nx).inserted {
                stack.append((nx, ny))
            }
            if seen.count > 2000 { return nil }
        }
        let bw = maxX - minX + 1, bh = maxY - minY + 1
        let fill = Double(seen.count) / Double(bw * bh)
        guard (4...48).contains(bw), (4...48).contains(bh), Double(bw) / Double(bh) > 0.6, Double(bw) / Double(bh) < 1.6,
              fill > 0.25, fill < 0.8,
              !isWhite(minX, minY), !isWhite(maxX, minY), !isWhite(minX, maxY), !isWhite(maxX, maxY)
        else { return nil }
        return CGPoint(x: Double(minX + maxX + 1) / 2, y: Double(minY + maxY + 1) / 2)
    }
}
