import CoreGraphics
import Foundation

public enum CorpseReader {
    /// The Corpos com loot in the Área do jogo: the sqm with the dotted white-blue ring the client
    /// draws on a corpse that still has loot, nearest first.
    /// - Parameters:
    ///   - image: the whole client window.
    ///   - gameArea: the Área do jogo (15×11 sqm), in captured window pixels. It may reach out of
    ///     the image; only the part inside is read.
    /// - Returns: nil when the Área do jogo isn't in the image.
    public static func read(image: CGImage, gameArea: CGRect) -> [SqmOffset]? {
        let grid = GameGrid(area: gameArea)
        guard let (buffer, origin) = grid.buffer(of: image) else { return nil }
        let tile = grid.tile
        let dots = HarmonyReader.blobs(in: buffer, matching: isRing)
            .filter { max($0.maxX - $0.minX, $0.maxY - $0.minY) + 1 <= Int(0.2 * tile) }
        return rings(of: dots, tile: tile)
            .map { grid.sqm(at: CGPoint(x: origin.x + $0.x, y: origin.y + $0.y)) }
            .sorted { (max(abs($0.dx), abs($0.dy)), $0.dy, $0.dx) < (max(abs($1.dx), abs($1.dy)), $1.dy, $1.dx) }
    }

    /// Centers of the rings the dots make: dots a few pixels apart, all around an empty middle,
    /// half a sqm across at most.
    static func rings(of dots: [(minX: Int, minY: Int, maxX: Int, maxY: Int)], tile: Double) -> [(x: Double, y: Double)] {
        let centers = dots.map { (x: Double($0.minX + $0.maxX) / 2, y: Double($0.minY + $0.maxY) / 2) }
        // Chains of dots, each within reach of the next.
        var group = Array(centers.indices)
        func root(_ i: Int) -> Int {
            var i = i
            while group[i] != i { i = group[i] }
            return i
        }
        let reach = 0.15 * tile
        for i in centers.indices {
            for j in centers.indices where j > i
                && hypot(centers[i].x - centers[j].x, centers[i].y - centers[j].y) <= reach {
                group[root(j)] = root(i)
            }
        }
        var rings: [(x: Double, y: Double)] = []
        for chain in Dictionary(grouping: centers.indices, by: root).values where chain.count >= 6 {
            let boxes = chain.map { dots[$0] }
            let minX = boxes.map(\.minX).min()!, maxX = boxes.map(\.maxX).max()!
            let minY = boxes.map(\.minY).min()!, maxY = boxes.map(\.maxY).max()!
            let w = Double(maxX - minX + 1), h = Double(maxY - minY + 1)
            guard (0.25 * tile...0.6 * tile).contains(w), (0.25 * tile...0.6 * tile).contains(h),
                  abs(w - h) <= 0.2 * max(w, h)
            else { continue }
            let center = (x: Double(minX + maxX) / 2, y: Double(minY + maxY) / 2)
            let radius = min(w, h) / 2
            let points = chain.map { centers[$0] }
            // Hollow: no dot near the middle.
            guard points.allSatisfy({ hypot($0.x - center.x, $0.y - center.y) >= 0.4 * radius }) else { continue }
            // All around: dots in at least 6 of the 8 directions from the middle.
            let octants = Set(points.map { p -> Int in
                let angle = atan2(p.y - center.y, p.x - center.x)
                return (Int(floor((angle + .pi) / (.pi / 4))) % 8 + 8) % 8
            })
            guard octants.count >= 6 else { continue }
            rings.append(center)
        }
        return rings
    }

    /// A dot of the ring: light gray-blue, from (86, 102, 130) to (104, 127, 159), bluer than
    /// green and greener than red.
    static func isRing(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        let r = Int(p.0), g = Int(p.1), b = Int(p.2)
        return b >= 110 && b - r >= 35 && g - r >= 8 && b - g >= 15
    }
}
