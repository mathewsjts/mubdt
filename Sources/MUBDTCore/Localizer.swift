import Foundation

public struct LocateResult: Sendable {
    public var position: Position
    /// Fraction of compared tiles whose color matched the map.
    public var score: Double
    public var compared: Int
    /// Another distant spot matched almost as well.
    public var ambiguous: Bool
}

/// Finds where the minimap grid sits on the world map.
public struct Localizer {
    public var minScore = 0.85
    /// Tiles around the player ignored because the white cross covers them.
    public var crossMask = 2

    public init() {}

    private struct Sample {
        var dx: Int
        var dy: Int
        var color: UInt8
    }

    private func samples(_ grid: MinimapGrid) -> [Sample] {
        var out: [Sample] = []
        out.reserveCapacity(grid.tiles.count)
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let color = grid.tiles[r * grid.cols + c]
                let dx = c - grid.playerCol, dy = r - grid.playerRow
                if color == unknownColor || (abs(dx) <= crossMask && abs(dy) <= crossMask) { continue }
                out.append(Sample(dx: dx, dy: dy, color: color))
            }
        }
        return out
    }

    /// Score of the grid with the player at map-local (px, py).
    private func score(_ samples: [Sample], colors: UnsafeBufferPointer<UInt8>, width: Int, height: Int, px: Int, py: Int) -> (score: Double, compared: Int) {
        var compared = 0, matched = 0
        for s in samples {
            let x = px + s.dx, y = py + s.dy
            if x < 0 || y < 0 || x >= width || y >= height { continue }
            let m = colors[y * width + x]
            if m == unknownColor { continue }
            compared += 1
            if m == s.color { matched += 1 }
        }
        return (compared == 0 ? 0 : Double(matched) / Double(compared), compared)
    }

    /// Evenly spread samples, skipping the minimap's dominant color while others remain.
    private static func spreadProbes(_ samples: [Sample], count: Int, counts: [Int]) -> [Sample] {
        var histogram = [Int](repeating: 0, count: 256)
        for s in samples { histogram[Int(s.color)] += 1 }
        let dominant = UInt8(histogram.indices.max { histogram[$0] < histogram[$1] }!)
        let varied = samples.filter { $0.color != dominant }
        let pool = varied.count >= count * 2 ? varied : samples
        let step = max(1, pool.count / count)
        return Array(stride(from: step / 2, to: pool.count, by: step).prefix(count).map { pool[$0] })
    }

    private func minCompared(_ samples: [Sample]) -> Int {
        max(40, samples.count / 3)
    }

    /// Search a small window around a known position (normal tracking, cheap).
    public func locateNear(_ grid: MinimapGrid, around center: Position, radius: Int, floor: FloorMap) -> LocateResult? {
        let samples = samples(grid)
        guard samples.count >= 40 else { return nil }
        let needed = minCompared(samples)
        let cx = center.x - floor.originX, cy = center.y - floor.originY
        var best: (score: Double, compared: Int, x: Int, y: Int, distance: Int)?
        floor.colors.withUnsafeBufferPointer { colors in
            for py in (cy - radius)...(cy + radius) {
                for px in (cx - radius)...(cx + radius) {
                    let (s, n) = score(samples, colors: colors, width: floor.width, height: floor.height, px: px, py: py)
                    guard n >= needed else { continue }
                    let distance = max(abs(px - cx), abs(py - cy))
                    if best == nil || s > best!.score + 1e-9 || (abs(s - best!.score) < 1e-9 && distance < best!.distance) {
                        best = (s, n, px, py, distance)
                    }
                }
            }
        }
        guard let best, best.score >= minScore else { return nil }
        return LocateResult(
            position: Position(x: best.x + floor.originX, y: best.y + floor.originY, z: floor.z),
            score: best.score, compared: best.compared, ambiguous: false
        )
    }

    /// Search the whole floor. Candidates are rejected early using a few probes spread over the
    /// minimap; map marks and other overlays make some probes wrong, so misses are tolerated.
    public func locateAnywhere(_ grid: MinimapGrid, floor: FloorMap) -> LocateResult? {
        let all = samples(grid)
        guard all.count >= 40 else { return nil }
        let needed = minCompared(all)
        let probes = Self.spreadProbes(all, count: 64, counts: floor.colorCounts)
        let maxMisses = probes.count / 4
        let width = floor.width, height = floor.height

        let chunks = 32
        var results = [[(Double, Int, Int, Int)]](repeating: [], count: chunks)
        floor.colors.withUnsafeBufferPointer { colors in
            results.withUnsafeMutableBufferPointer { out in
                DispatchQueue.concurrentPerform(iterations: chunks) { chunk in
                    var local: [(Double, Int, Int, Int)] = []
                    let rowsPerChunk = (height + chunks - 1) / chunks
                    for py in (chunk * rowsPerChunk)..<min(height, (chunk + 1) * rowsPerChunk) {
                        for px in 0..<width {
                            var misses = 0, compared = 0
                            for p in probes {
                                let x = px + p.dx, y = py + p.dy
                                if x < 0 || y < 0 || x >= width || y >= height { continue }
                                let m = colors[y * width + x]
                                if m == unknownColor { continue }
                                compared += 1
                                if m != p.color {
                                    misses += 1
                                    if misses > maxMisses { break }
                                }
                            }
                            guard misses <= maxMisses, compared >= probes.count / 2 else { continue }
                            let (s, n) = score(all, colors: colors, width: width, height: height, px: px, py: py)
                            if n >= needed && s >= minScore { local.append((s, n, px, py)) }
                        }
                    }
                    out[chunk] = local
                }
            }
        }

        let candidates = results.flatMap { $0 }.sorted { $0.0 > $1.0 }
        guard let best = candidates.first else { return nil }
        let rival = candidates.dropFirst().first { max(abs($0.2 - best.2), abs($0.3 - best.3)) > 3 }
        return LocateResult(
            position: Position(x: best.2 + floor.originX, y: best.3 + floor.originY, z: floor.z),
            score: best.0, compared: best.1,
            ambiguous: rival.map { best.0 - $0.0 < 0.03 } ?? false
        )
    }
}
