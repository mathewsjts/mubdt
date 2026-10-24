import CoreGraphics
import Foundation

/// Follows the character on the map through the minimap, frame after frame: a cheap search
/// around the last position (same floor, then the floors stairs, ladders and holes lead to), and
/// a search of the whole map when lost. Used by the Cavebot, and by the Targeting when the
/// Cavebot isn't running. Not thread-safe: owned by one loop.
final class MinimapTracker {
    let store: MapStore
    /// Where the character was last found; set by hand to seed the next search.
    var position: Position?
    private let localizer = Localizer()
    private var lastGlobalSearch = Date.distantPast
    private var lastTileSize: Double?

    init(store: MapStore) {
        self.store = store
    }

    /// The minimap of the frame, in the area calibrated; nil without one or when it doesn't read.
    func readGrid(_ frame: CapturedFrame, config: BotConfig) -> MinimapGrid? {
        guard let rect = config.minimapRect else { return nil }
        let grid = MinimapReader.read(
            image: frame.image, crop: frame.pixelRect(forPoints: rect), palette: store.palette,
            tileSize: config.tileSize, sizeHint: lastTileSize, playerOffset: (config.playerOffsetX, config.playerOffsetY)
        )
        lastTileSize = grid?.tileSize
        return grid
    }

    /// Finds the character and keeps it as `position`. Lost, the whole map is searched at most
    /// every 1.5 s; `global` tells a fix found that way.
    func locate(_ grid: MinimapGrid) async -> (fix: LocateResult, global: Bool)? {
        if let last = position {
            for (dz, radius) in [(0, 12), (-1, 5), (1, 5), (-2, 5), (2, 5)] {
                let z = last.z + dz
                guard (0...15).contains(z), let floor = try? await store.floor(z),
                      let result = localizer.locateNear(grid, around: Position(x: last.x, y: last.y, z: z), radius: radius, floor: floor)
                else { continue }
                if dz == 0 || result.score >= 0.9 {
                    position = result.position
                    return (result, false)
                }
            }
        }
        guard Date().timeIntervalSince(lastGlobalSearch) > 1.5 else { return nil }
        lastGlobalSearch = Date()
        guard let result = await globalSearch(grid, preferred: position?.z) else { return nil }
        position = result.position
        return (result, true)
    }

    /// One search near `near` (when given), else of the whole map; leaves `position` alone.
    func analyze(_ grid: MinimapGrid, near: Position?) async -> LocateResult? {
        if let near, let floor = try? await store.floor(near.z),
           let local = localizer.locateNear(grid, around: near, radius: 12, floor: floor) {
            return local
        }
        return await globalSearch(grid, preferred: near?.z)
    }

    private func globalSearch(_ grid: MinimapGrid, preferred: Int?) async -> LocateResult? {
        var order = [preferred ?? 7, 7, 8, 6, 9, 5, 10, 4, 11, 3, 12, 13, 14, 15, 2, 1, 0]
        var seen = Set<Int>()
        order = order.filter { seen.insert($0).inserted }
        var best: LocateResult?
        for z in order {
            guard let floor = try? await store.floor(z), let result = localizer.locateAnywhere(grid, floor: floor) else { continue }
            if result.score >= 0.93 && !result.ambiguous { return result }
            if best == nil || result.score > best!.score { best = result }
        }
        return best
    }
}
