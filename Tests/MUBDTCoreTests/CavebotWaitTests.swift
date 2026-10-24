import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

/// Where the character stands in the fake world, and the waypoint east of it.
private let start = Position(x: 32128, y: 32128, z: 7)
private let goal = start.offset(dx: 12, dy: 0)
/// Tiles of the minimap on screen, 2 pixels each.
private let minimapTiles = 61, tilePixels = 2

/// A client minimap folder with one 256 × 256 sqm piece of floor 7: random colored blobs (so
/// every place is distinct), all walkable.
private func makeClientMinimap() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mubdt-cavebot-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let colors: [(UInt8, UInt8, UInt8)] = [(0, 204, 0), (153, 153, 153), (255, 51, 0), (51, 102, 153), (102, 102, 102), (255, 255, 0), (153, 51, 0)]
    let size = 256
    var rng: UInt64 = 7
    func next() -> Int {
        rng = rng &* 6364136223846793005 &+ 1442695040888963407
        return Int(rng >> 33)
    }
    var pixels = [UInt8](repeating: 0, count: size * size * 4)
    func paint(_ x: Int, _ y: Int, _ c: (UInt8, UInt8, UInt8)) {
        let i = (y * size + x) * 4
        (pixels[i], pixels[i + 1], pixels[i + 2], pixels[i + 3]) = (c.0, c.1, c.2, 255)
    }
    for y in 0..<size { for x in 0..<size { paint(x, y, colors[0]) } }
    for _ in 0..<1500 {
        let cx = next() % size, cy = next() % size, r = 1 + next() % 4, c = colors[next() % colors.count]
        for y in max(0, cy - r)..<min(size, cy + r) { for x in max(0, cx - r)..<min(size, cx + r) { paint(x, y, c) } }
    }
    try writePNG(try image(pixels, size: size), to: dir.appendingPathComponent("Minimap_Color_32000_32000_7.png"))
    let walkable = [UInt8](repeating: 100, count: size * size * 4).enumerated().map { $0.offset % 4 == 3 ? 255 : $0.element }
    try writePNG(try image(walkable, size: size), to: dir.appendingPathComponent("Minimap_WaypointCost_32000_32000_7.png"))
    return dir
}

private func image(_ rgba: [UInt8], size: Int) throws -> CGImage {
    let provider = try #require(CGDataProvider(data: Data(rgba) as CFData))
    return try #require(CGImage(
        width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
    ))
}

/// The client's minimap with the character at `start` and nothing else on screen: the window is
/// just the minimap, 2 pixels per sqm.
private func minimapWindow(_ store: MapStore) async throws -> CGImage {
    let floor = try await store.floor(7)
    var tiles = [UInt8](repeating: unknownColor, count: minimapTiles * minimapTiles * tilePixels * tilePixels)
    let side = minimapTiles * tilePixels
    for y in 0..<side {
        for x in 0..<side {
            tiles[y * side + x] = floor.color(x: start.x + x / tilePixels - minimapTiles / 2, y: start.y + y / tilePixels - minimapTiles / 2)
        }
    }
    return try #require(store.palette.makeImage(indices: tiles, width: side, height: side))
}

private struct StillCharacter: FrameCapturing {
    let image: CGImage

    func capture() async throws -> CapturedFrame {
        CapturedFrame(image: image, windowFrame: CGRect(x: 0, y: 0, width: image.width, height: image.height), scale: 1, pid: 42)
    }
}

/// The Targeting's answer to "busy?", and the clicks and Log lines of the Cavebot.
private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _busy = false
    private var _clicks: [CGPoint] = []
    private var _logs: [String] = []
    private var _statuses: [BotStatus] = []

    var busy: Bool {
        get { lock.withLock { _busy } }
        set { lock.withLock { _busy = newValue } }
    }
    var clicks: [CGPoint] { lock.withLock { _clicks } }
    var logs: [String] { lock.withLock { _logs } }
    var statuses: [BotStatus] { lock.withLock { _statuses } }

    func click(_ point: CGPoint) { lock.withLock { _clicks.append(point) } }
    func log(_ text: String) { lock.withLock { _logs.append(text) } }
    func status(_ status: BotStatus) { lock.withLock { _statuses.append(status) } }
}

private func eventually(timeout: TimeInterval = 5, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { return false }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return true
}

@Test func cavebotWaitsWhileTheTargetingIsBusyAndWalksWhenItIsFree() async throws {
    let store = MapStore(source: .clientMinimap(path: try makeClientMinimap().path), cacheDirectory: FileManager.default.temporaryDirectory)
    let recorder = Recorder()
    recorder.busy = true
    let cavebot = Cavebot(
        store: store, frames: FrameSource(capturer: StillCharacter(image: try await minimapWindow(store))),
        mouse: { point, _, _ in recorder.click(point) },
        targetingBusy: { recorder.busy }
    )
    var config = BotConfig()
    let side = Double(minimapTiles * tilePixels)
    config.minimapRect = CGRect(x: 0, y: 0, width: side, height: side)
    config.tileSize = Double(tilePixels)
    config.activateTibia = false
    config.tickInterval = 0.05
    // The character never moves here: without the fight, the waypoint would be skipped quickly.
    config.stuckTimeout = 0.3
    cavebot.update(config: config)
    cavebot.update(script: Script(name: "teste", waypoints: [Waypoint(position: goal), Waypoint(position: start.offset(dx: -12, dy: 0))], loop: true))
    cavebot.onLog = { recorder.log($0) }
    cavebot.onStatus = { recorder.status($0) }

    cavebot.start(mode: .walk, startIndex: 0)
    #expect(await eventually { recorder.statuses.contains { $0.position == start } })
    // Fighting for several times the stuck timeout.
    try await Task.sleep(nanoseconds: 1_000_000_000)
    #expect(recorder.clicks.isEmpty)
    #expect(!recorder.logs.contains { $0.hasPrefix("Preso no waypoint") })
    #expect(recorder.statuses.last?.message == "Esperando o Targeting")
    #expect(recorder.statuses.last?.waypointIndex == 0)

    recorder.busy = false
    #expect(await eventually { !recorder.clicks.isEmpty })
    let logsAtFirstClick = recorder.logs
    cavebot.stop()

    // Free again, it walks to the same waypoint: the time spent fighting didn't count as stuck.
    #expect(!logsAtFirstClick.contains { $0.hasPrefix("Preso no waypoint") })
    let click = try #require(recorder.clicks.first)
    #expect(click.x > side / 2)
}
