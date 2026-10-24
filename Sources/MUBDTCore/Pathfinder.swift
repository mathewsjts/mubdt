import Foundation

/// A* over a floor's walking costs. Used to pick minimap click points that keep the
/// character on a real route instead of clicking straight through walls.
public enum Pathfinder {
    /// What a search found.
    public enum Search: Equatable, Sendable {
        /// The path, start and goal included.
        case found([Position])
        /// The map data has no way from start to goal.
        case noPath
        /// Nothing can be said: start or goal is past the map data, or they're too far apart to
        /// search.
        case unknown
    }

    /// Path from `start` to `goal` (both included). The goal is allowed even when it is not
    /// walkable (stairs, ladders and holes are marked as obstacles in the cost data).
    /// The search is limited to a box around start and goal; a wider box is tried when the
    /// route needs a long detour.
    public static func search(on floor: FloorMap, from start: Position, to goal: Position) -> Search {
        if start.x == goal.x && start.y == goal.y { return .found([start]) }
        let near = aStar(floor, start, goal, margin: 48)
        if case .found = near { return near }
        return aStar(floor, start, goal, margin: 200)
    }

    /// The path, or nil when there's none or nothing can be said (see `search`).
    public static func findPath(on floor: FloorMap, from start: Position, to goal: Position) -> [Position]? {
        if case let .found(path) = search(on: floor, from: start, to: goal) { path } else { nil }
    }

    private static func aStar(_ floor: FloorMap, _ start: Position, _ goal: Position, margin: Int, maxBox: Int = 800) -> Search {
        let minX = max(floor.originX, min(start.x, goal.x) - margin)
        let minY = max(floor.originY, min(start.y, goal.y) - margin)
        let maxX = min(floor.originX + floor.width - 1, max(start.x, goal.x) + margin)
        let maxY = min(floor.originY + floor.height - 1, max(start.y, goal.y) + margin)
        let w = maxX - minX + 1, h = maxY - minY + 1
        guard w > 0, h > 0, w <= maxBox, h <= maxBox,
              floor.contains(x: start.x, y: start.y), floor.contains(x: goal.x, y: goal.y)
        else { return .unknown }

        let count = w * h
        func index(_ x: Int, _ y: Int) -> Int { (y - minY) * w + (x - minX) }
        let startIndex = index(start.x, start.y), goalIndex = index(goal.x, goal.y)

        var cost = [UInt8](repeating: 255, count: count)
        for y in minY...maxY {
            for x in minX...maxX { cost[index(x, y)] = floor.cost(x: x, y: y) }
        }
        cost[goalIndex] = max(1, min(cost[goalIndex], 120))
        cost[startIndex] = max(1, min(cost[startIndex], 120))

        var g = [Float](repeating: .infinity, count: count)
        var parent = [Int32](repeating: -1, count: count)
        var closed = [Bool](repeating: false, count: count)
        var heap = MinHeap()
        let minStep: Float = 40

        func heuristic(_ i: Int) -> Float {
            let dx = abs(i % w - goalIndex % w), dy = abs(i / w - goalIndex / w)
            return Float(max(dx, dy)) * minStep
        }

        g[startIndex] = 0
        heap.push(heuristic(startIndex), startIndex)
        let neighbors = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)]

        while let (_, current) = heap.pop() {
            if current == goalIndex { break }
            if closed[current] { continue }
            closed[current] = true
            let cx = current % w, cy = current / w
            for (dx, dy) in neighbors {
                let nx = cx + dx, ny = cy + dy
                guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                let n = ny * w + nx
                if closed[n] || cost[n] == 255 { continue }
                let diagonal = dx != 0 && dy != 0
                // No corner cutting: both orthogonal neighbours must be free for a diagonal step.
                if diagonal && (cost[cy * w + nx] == 255 || cost[ny * w + cx] == 255) { continue }
                let step = Float(cost[n]) * (diagonal ? 2 : 1)
                let candidate = g[current] + step
                if candidate < g[n] {
                    g[n] = candidate
                    parent[n] = Int32(current)
                    heap.push(candidate + heuristic(n), n)
                }
            }
        }

        guard g[goalIndex] < .infinity else { return .noPath }
        var path: [Position] = []
        var i = goalIndex
        while i != -1 {
            path.append(Position(x: minX + i % w, y: minY + i / w, z: floor.z))
            i = Int(parent[i])
        }
        return .found(path.reversed())
    }
}

private struct MinHeap {
    private var items: [(Float, Int)] = []

    mutating func push(_ priority: Float, _ value: Int) {
        items.append((priority, value))
        var i = items.count - 1
        while i > 0 {
            let p = (i - 1) / 2
            if items[p].0 <= items[i].0 { break }
            items.swapAt(p, i)
            i = p
        }
    }

    mutating func pop() -> (Float, Int)? {
        guard !items.isEmpty else { return nil }
        let top = items[0]
        let last = items.removeLast()
        if !items.isEmpty {
            items[0] = last
            var i = 0
            while true {
                let l = 2 * i + 1, r = l + 1
                var m = i
                if l < items.count && items[l].0 < items[m].0 { m = l }
                if r < items.count && items[r].0 < items[m].0 { m = r }
                if m == i { break }
                items.swapAt(m, i)
                i = m
            }
        }
        return top
    }
}
