import CoreGraphics
import Testing
@testable import MUBDTCore

private let colors: [(UInt8, UInt8, UInt8)] = [
    (0, 204, 0), (153, 153, 153), (255, 51, 0), (51, 102, 153), (102, 102, 102), (255, 255, 0), (153, 51, 0),
]

/// A floor with random colored blobs (so every area is distinct) and a vertical wall at x = 50.
private func makeFloor(palette: Palette, size: Int = 160, seed: UInt64 = 42) -> FloorMap {
    let indices = colors.map { palette.indexRegistering(r: $0.0, g: $0.1, b: $0.2) }
    var rng = seed
    func next() -> Int {
        rng = rng &* 6364136223846793005 &+ 1442695040888963407
        return Int(rng >> 33)
    }
    var tiles = [UInt8](repeating: indices[0], count: size * size)
    for _ in 0..<400 {
        let cx = next() % size, cy = next() % size, r = 1 + next() % 4, c = indices[next() % indices.count]
        for y in max(0, cy - r)..<min(size, cy + r) {
            for x in max(0, cx - r)..<min(size, cx + r) { tiles[y * size + x] = c }
        }
    }
    var costs = [UInt8](repeating: 100, count: size * size)
    for y in 0..<(size - 20) { costs[y * size + 50] = 255 }
    return FloorMap(z: 7, originX: 32000, originY: 32000, width: size, height: size, colors: tiles, costs: costs, palette: palette)
}

/// What the minimap would show with the player at `p`.
private func makeGrid(_ floor: FloorMap, player p: Position, cols: Int = 40, rows: Int = 40) -> MinimapGrid {
    var tiles = [UInt8](repeating: unknownColor, count: cols * rows)
    for r in 0..<rows {
        for c in 0..<cols { tiles[r * cols + c] = floor.color(x: p.x + c - cols / 2, y: p.y + r - rows / 2) }
    }
    return MinimapGrid(cols: cols, rows: rows, tiles: tiles, playerCol: cols / 2, playerRow: rows / 2, tileSize: 2, origin: .zero)
}

@Test func parsesCoordinates() {
    #expect(Position.parse("32416,32150,7")?.position == Position(x: 32416, y: 32150, z: 7))
    #expect(Position.parse(" 32416, 32150, 7 ")?.position == Position(x: 32416, y: 32150, z: 7))
    let link = Position.parse("https://tibiamaps.io/map#32416,32150,7:1")
    #expect(link?.position == Position(x: 32416, y: 32150, z: 7))
    #expect(link?.zoom == 1)
    #expect(Position.parse("32416,32150,16") == nil)
    #expect(Position.parse("abc") == nil)
}

@Test func locatesAnywhereAndNearby() throws {
    let palette = Palette()
    let floor = makeFloor(palette: palette)
    let truth = Position(x: 32090, y: 32070, z: 7)
    let grid = makeGrid(floor, player: truth)

    let localizer = Localizer()
    let global = try #require(localizer.locateAnywhere(grid, floor: floor))
    #expect(global.position == truth)

    let near = try #require(localizer.locateNear(grid, around: truth.offset(dx: 4, dy: -3), radius: 6, floor: floor))
    #expect(near.position == truth)
}

@Test func toleratesOverlaysOnTheMinimap() throws {
    let palette = Palette()
    let floor = makeFloor(palette: palette)
    let truth = Position(x: 32060, y: 32100, z: 7)
    var grid = makeGrid(floor, player: truth)
    // A map mark icon covering a 5x5 area with a wrong color.
    for r in 5..<10 { for c in 5..<10 { grid.tiles[r * grid.cols + c] = 2 } }
    #expect(Localizer().locateAnywhere(grid, floor: floor)?.position == truth)
}

@Test func readsScaledMinimapImage() throws {
    let palette = Palette()
    let floor = makeFloor(palette: palette)
    let truth = Position(x: 32080, y: 32080, z: 7)
    let expected = makeGrid(floor, player: truth, cols: 50, rows: 50)

    // Render the grid at 3 pixels per tile with a 1 pixel offset, like a scaled client minimap.
    let scale = 3, offset = 1, size = expected.cols * scale + 2
    var pixels = [UInt8](repeating: 0, count: size * size)
    for y in 0..<size {
        for x in 0..<size {
            let c = (x - offset) / scale, r = (y - offset) / scale
            if x >= offset && y >= offset && c < expected.cols && r < expected.rows { pixels[y * size + x] = expected.tile(c, r) }
        }
    }
    let image = try #require(palette.makeImage(indices: pixels, width: size, height: size))
    let grid = try #require(MinimapReader.read(image: image, crop: CGRect(x: 0, y: 0, width: size, height: size), palette: palette))
    #expect(abs(grid.tileSize - 3) < 0.01)
    #expect(grid.cols == expected.cols)
    #expect(grid.tiles == expected.tiles)
}

@Test func pathGoesAroundWalls() throws {
    let floor = makeFloor(palette: Palette())
    let start = Position(x: 32040, y: 32010, z: 7), goal = Position(x: 32060, y: 32010, z: 7)
    let path = try #require(Pathfinder.findPath(on: floor, from: start, to: goal))
    #expect(path.first == start)
    #expect(path.last == goal)
    #expect(!path.contains { $0.x == 32050 && $0.y < 32140 })
    #expect(path.count > 100)
}

@Test func pathAcceptsUnwalkableGoal() throws {
    let floor = makeFloor(palette: Palette())
    let start = Position(x: 32045, y: 32010, z: 7), stairs = Position(x: 32050, y: 32012, z: 7)
    let path = try #require(Pathfinder.findPath(on: floor, from: start, to: stairs))
    #expect(path.last == stairs)
}

@Test func parsesHotkeys() {
    #expect(Input.parseHotkey("F5")?.0 == 96)
    #expect(Input.parseHotkey("ctrl+r")?.1.contains(.maskControl) == true)
    #expect(Input.parseHotkey("hyper+?") == nil)
}

@Test func readsFractionalSmoothedMinimap() throws {
    let palette = Palette()
    let floor = makeFloor(palette: palette)
    let truth = Position(x: 32080, y: 32080, z: 7)
    // Odd size so the center tile (the player, without a cross here) is unambiguous.
    let expected = makeGrid(floor, player: truth, cols: 61, rows: 61)
    let source = try #require(palette.makeImage(indices: expected.tiles, width: expected.cols, height: expected.rows))

    // Scale by 3.5 with smoothing, like the client's zoomed minimap on a Retina screen.
    let size = Int(Double(expected.cols) * 3.5)
    let ctx = try #require(CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ))
    ctx.interpolationQuality = .high
    ctx.draw(source, in: CGRect(x: 0, y: 0, width: size, height: size))
    let image = try #require(ctx.makeImage())

    let grid = try #require(MinimapReader.read(image: image, crop: CGRect(x: 0, y: 0, width: size, height: size), palette: palette))
    #expect(abs(grid.tileSize - 3.5) < 0.02)
    #expect(Localizer().locateAnywhere(grid, floor: floor)?.position == truth)
}
