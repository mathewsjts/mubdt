import CoreGraphics
import Foundation

/// One floor of the world map: palette indices for matching, walking costs for pathfinding.
public final class FloorMap: @unchecked Sendable {
    public let z: Int
    public let originX: Int
    public let originY: Int
    public let width: Int
    public let height: Int
    /// Palette index per tile, `unknownColor` when unexplored.
    public let colors: [UInt8]
    /// Walking friction per tile, 255 when not walkable.
    public let costs: [UInt8]
    /// How many tiles of each palette index exist on this floor (used to pick rare colors first).
    public let colorCounts: [Int]
    public let image: CGImage?

    init(z: Int, originX: Int, originY: Int, width: Int, height: Int, colors: [UInt8], costs: [UInt8], palette: Palette) {
        self.z = z
        self.originX = originX
        self.originY = originY
        self.width = width
        self.height = height
        self.colors = colors
        self.costs = costs
        var counts = [Int](repeating: 0, count: 256)
        for c in colors { counts[Int(c)] += 1 }
        colorCounts = counts
        image = palette.makeImage(indices: colors, width: width, height: height)
    }

    public func contains(x: Int, y: Int) -> Bool {
        x >= originX && y >= originY && x < originX + width && y < originY + height
    }

    public func color(x: Int, y: Int) -> UInt8 {
        guard contains(x: x, y: y) else { return unknownColor }
        return colors[(y - originY) * width + (x - originX)]
    }

    public func cost(x: Int, y: Int) -> UInt8 {
        guard contains(x: x, y: y) else { return 255 }
        return costs[(y - originY) * width + (x - originX)]
    }

    public func isWalkable(x: Int, y: Int) -> Bool { cost(x: x, y: y) != 255 }
}

public enum MapSource: Codable, Equatable, Hashable, Sendable {
    /// Fully explored maps from github.com/tibiamaps/tibia-map-data (downloaded and cached).
    case tibiaMaps
    /// The Tibia client's own minimap folder (Minimap_Color_x_y_z.png / Minimap_WaypointCost_x_y_z.png).
    case clientMinimap(path: String)

    public static var defaultClientMinimapPath: String {
        NSHomeDirectory() + "/Library/Application Support/CipSoft GmbH/Tibia/packages/Tibia.app/Contents/Resources/minimap"
    }
}

public enum MapError: LocalizedError {
    case download(String)
    case decode(String)
    case emptyFolder(String)

    public var errorDescription: String? {
        switch self {
        case .download(let s): "Falha ao baixar \(s)"
        case .decode(let s): "Falha ao decodificar \(s)"
        case .emptyFolder(let s): "Nenhum arquivo de minimapa em \(s)"
        }
    }
}

public final class MapStore: @unchecked Sendable {
    public static let tibiaMapsBaseURL = URL(string: "https://tibiamaps.github.io/tibia-map-data/")!

    public let palette = Palette()
    public let source: MapSource
    public let cacheDirectory: URL

    private let lock = NSLock()
    private var floors: [Int: FloorMap] = [:]
    private var loading: [Int: Task<FloorMap, Error>] = [:]
    private var clientTiles: [ClientTile]?

    public init(source: MapSource, cacheDirectory: URL) {
        self.source = source
        self.cacheDirectory = cacheDirectory
    }

    public func cached(_ z: Int) -> FloorMap? {
        lock.withLock { floors[z] }
    }

    public func floor(_ z: Int) async throws -> FloorMap {
        let task: Task<FloorMap, Error> = lock.withLock {
            if let existing = loading[z] { return existing }
            let t = Task.detached(priority: .userInitiated) { [self] in try self.build(z) }
            loading[z] = t
            return t
        }
        do {
            let map = try await task.value
            lock.withLock { floors[z] = map }
            return map
        } catch {
            _ = lock.withLock { loading.removeValue(forKey: z) }
            throw error
        }
    }

    /// Removes downloaded tibiamaps files so the next load fetches fresh copies.
    public func clearDownloadCache() throws {
        let fm = FileManager.default
        for file in (try? fm.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "png" {
            try fm.removeItem(at: file)
        }
    }

    // MARK: - Building

    private func build(_ z: Int) throws -> FloorMap {
        switch source {
        case .tibiaMaps: try buildFromTibiaMaps(z)
        case .clientMinimap(let path): try buildFromClient(z, folder: path)
        }
    }

    private func buildFromTibiaMaps(_ z: Int) throws -> FloorMap {
        let id = String(format: "%02d", z)
        let mapImage = try cachedDownload("floor-\(id)-map.png")
        let pathImage = try cachedDownload("floor-\(id)-path.png")
        guard let mapPixels = RGBABuffer(image: mapImage), let pathPixels = RGBABuffer(image: pathImage),
              mapPixels.width == pathPixels.width, mapPixels.height == pathPixels.height
        else { throw MapError.decode("floor-\(id)") }

        let w = mapPixels.width, h = mapPixels.height
        var colors = [UInt8](repeating: unknownColor, count: w * h)
        var costs = [UInt8](repeating: 255, count: w * h)
        var colorCache: [UInt32: UInt8] = [:]
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                colors[i] = indexFor(mapPixels.pixel(x, y), cache: &colorCache)
                costs[i] = Self.costFor(pathPixels.pixel(x, y))
            }
        }
        // Bounds published in tibia-map-data/bounds.json.
        return FloorMap(z: z, originX: 31744, originY: 30976, width: w, height: h, colors: colors, costs: costs, palette: palette)
    }

    private func cachedDownload(_ name: String) throws -> CGImage {
        let local = cacheDirectory.appendingPathComponent(name)
        if let image = loadCGImage(url: local) { return image }
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let remote = Self.tibiaMapsBaseURL.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: remote), let image = loadCGImage(data: data) else {
            throw MapError.download(remote.absoluteString)
        }
        try data.write(to: local)
        return image
    }

    private struct ClientTile {
        let x: Int, y: Int, z: Int
        let color: URL?
        let cost: URL?
    }

    private func scanClientFolder(_ folder: String) throws -> [ClientTile] {
        if let tiles = lock.withLock({ clientTiles }) { return tiles }
        let url = URL(fileURLWithPath: folder)
        let files = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
        var byKey: [String: (color: URL?, cost: URL?)] = [:]
        for file in files where file.pathExtension.lowercased() == "png" {
            let parts = file.deletingPathExtension().lastPathComponent.split(separator: "_")
            guard parts.count == 5, parts[0] == "Minimap" else { continue }
            let key = parts[2...4].joined(separator: "_")
            var entry = byKey[key] ?? (nil, nil)
            if parts[1] == "Color" { entry.color = file } else if parts[1] == "WaypointCost" { entry.cost = file }
            byKey[key] = entry
        }
        let tiles = byKey.compactMap { key, files -> ClientTile? in
            let n = key.split(separator: "_").compactMap { Int($0) }
            guard n.count == 3 else { return nil }
            return ClientTile(x: n[0], y: n[1], z: n[2], color: files.color, cost: files.cost)
        }
        guard !tiles.isEmpty else { throw MapError.emptyFolder(folder) }
        lock.withLock { clientTiles = tiles }
        return tiles
    }

    private func buildFromClient(_ z: Int, folder: String) throws -> FloorMap {
        let tiles = try scanClientFolder(folder)
        // Same bounds for every floor so coordinates line up when switching floors.
        let originX = tiles.map(\.x).min()!, originY = tiles.map(\.y).min()!
        let w = tiles.map(\.x).max()! + 256 - originX, h = tiles.map(\.y).max()! + 256 - originY
        var colors = [UInt8](repeating: unknownColor, count: w * h)
        var costs = [UInt8](repeating: 255, count: w * h)
        var colorCache: [UInt32: UInt8] = [:]

        for tile in tiles where tile.z == z {
            let ox = tile.x - originX, oy = tile.y - originY
            if let url = tile.color, let img = loadCGImage(url: url), let px = RGBABuffer(image: img) {
                for y in 0..<min(px.height, 256) {
                    for x in 0..<min(px.width, 256) {
                        colors[(oy + y) * w + ox + x] = indexFor(px.pixel(x, y), cache: &colorCache)
                    }
                }
            }
            if let url = tile.cost, let img = loadCGImage(url: url), let px = RGBABuffer(image: img) {
                for y in 0..<min(px.height, 256) {
                    for x in 0..<min(px.width, 256) {
                        costs[(oy + y) * w + ox + x] = Self.costFor(px.pixel(x, y))
                    }
                }
            }
        }
        return FloorMap(z: z, originX: originX, originY: originY, width: w, height: h, colors: colors, costs: costs, palette: palette)
    }

    private func indexFor(_ p: (UInt8, UInt8, UInt8), cache: inout [UInt32: UInt8]) -> UInt8 {
        let key = UInt32(p.0) << 16 | UInt32(p.1) << 8 | UInt32(p.2)
        if let idx = cache[key] { return idx }
        let idx = palette.indexRegistering(r: p.0, g: p.1, b: p.2)
        cache[key] = idx
        return idx
    }

    /// Path images are grayscale friction; yellow = not walkable, magenta = unexplored.
    static func costFor(_ p: (UInt8, UInt8, UInt8)) -> UInt8 {
        let (r, g, b) = p
        if r > 200 && g > 200 && b < 100 { return 255 }
        if r > 200 && b > 200 && g < 100 { return 255 }
        return max(1, min(254, r))
    }
}
