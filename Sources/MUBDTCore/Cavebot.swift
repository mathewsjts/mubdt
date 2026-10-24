import CoreGraphics
import Foundation

public struct BotConfig: Codable, Equatable, Sendable {
    /// Minimap area in points, relative to the Tibia window's top-left corner.
    public var minimapRect: CGRect?
    /// Game view (15x11 tiles) in points, relative to the window. Needed for use/useWith waypoints.
    public var gameRect: CGRect?
    /// Forced minimap pixels per tile; auto-detected when nil.
    public var tileSize: Double?
    public var playerOffsetX = 0
    public var playerOffsetY = 0
    public var tickInterval = 0.2
    public var activateTibia = true
    public var restoreCursor = true
    public var useButton: MouseButton = .right
    /// Seconds without moving before a waypoint is skipped.
    public var stuckTimeout = 20.0
    /// Tiles kept away from the minimap border when choosing where to click.
    public var clickMargin = 3
    /// Seconds standing still before clicking again.
    public var idleBeforeReclick = 1.0
    /// HP and Mana bars selected by hand, in captured window pixels; used instead of the
    /// automatic detection when set.
    public var vitalsAreas: VitalsAreas?
    /// Regras de cura and timings of the Healer. Whether the Healer is on is not saved.
    public var healer = HealerConfig()
    /// Regras de ataque, timings and keys of the Targeting. Whether the Targeting is on is not saved.
    public var targeting = TargetingConfig()

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = BotConfig()
        minimapRect = try c.decodeIfPresent(CGRect.self, forKey: .minimapRect)
        gameRect = try c.decodeIfPresent(CGRect.self, forKey: .gameRect)
        tileSize = try c.decodeIfPresent(Double.self, forKey: .tileSize)
        playerOffsetX = try c.decodeIfPresent(Int.self, forKey: .playerOffsetX) ?? d.playerOffsetX
        playerOffsetY = try c.decodeIfPresent(Int.self, forKey: .playerOffsetY) ?? d.playerOffsetY
        tickInterval = try c.decodeIfPresent(Double.self, forKey: .tickInterval) ?? d.tickInterval
        activateTibia = try c.decodeIfPresent(Bool.self, forKey: .activateTibia) ?? d.activateTibia
        restoreCursor = try c.decodeIfPresent(Bool.self, forKey: .restoreCursor) ?? d.restoreCursor
        useButton = try c.decodeIfPresent(MouseButton.self, forKey: .useButton) ?? d.useButton
        stuckTimeout = try c.decodeIfPresent(Double.self, forKey: .stuckTimeout) ?? d.stuckTimeout
        clickMargin = try c.decodeIfPresent(Int.self, forKey: .clickMargin) ?? d.clickMargin
        idleBeforeReclick = try c.decodeIfPresent(Double.self, forKey: .idleBeforeReclick) ?? d.idleBeforeReclick
        vitalsAreas = try c.decodeIfPresent(VitalsAreas.self, forKey: .vitalsAreas)
        healer = try c.decodeIfPresent(HealerConfig.self, forKey: .healer) ?? d.healer
        targeting = try c.decodeIfPresent(TargetingConfig.self, forKey: .targeting) ?? d.targeting
    }
}

public struct BotStatus: @unchecked Sendable {
    public var mode: Cavebot.Mode?
    public var position: Position?
    public var score: Double = 0
    public var waypointIndex: Int = 0
    public var message: String = ""
    public var path: [Position] = []
    public var clickTarget: Position?
    public var grid: MinimapGrid?
    public var frame: CapturedFrame?

    public init(mode: Cavebot.Mode? = nil, position: Position? = nil, waypointIndex: Int = 0, message: String = "") {
        self.mode = mode
        self.position = position
        self.waypointIndex = waypointIndex
        self.message = message
    }
}

/// Reads the minimap every tick, keeps track of the player position and walks the
/// waypoint list by clicking on the minimap.
public final class Cavebot: @unchecked Sendable {
    public enum Mode: Sendable { case track, walk }

    public let store: MapStore
    public var onStatus: (@MainActor (BotStatus) -> Void)?
    public var onLog: (@MainActor (String) -> Void)?

    private let frames: FrameSource
    private let localizer = Localizer()
    private let lock = NSLock()
    private var script = Script()
    private var config = BotConfig()
    private var pendingHint: Position?
    private var loop: Task<Void, Never>?
    private var generation = 0

    // Loop state, only touched from the loop task.
    private var mode: Mode = .track
    private var position: Position?
    private var lastGlobalSearch = Date.distantPast
    private var lastMove = Date()
    private var index = -1
    private var waypointStarted = Date()
    private var lastClick = Date.distantPast
    private var lastClickTarget: Position?
    private var lastAction = Date.distantPast
    private var actionCount = 0
    private var lastLog = ""
    private var lastTileSize: Double?

    public init(store: MapStore, frames: FrameSource) {
        self.store = store
        self.frames = frames
    }

    public var isRunning: Bool { lock.withLock { loop != nil } }

    public func update(script: Script) { lock.withLock { self.script = script } }
    public func update(config: BotConfig) { lock.withLock { self.config = config } }

    /// "I'm here": seeds tracking so the first fix is a cheap local search.
    public func hint(_ position: Position) { lock.withLock { pendingHint = position } }

    public func start(mode: Mode, startIndex: Int?) {
        stop()
        self.mode = mode
        index = startIndex ?? -1
        resetWaypointState()
        let id = lock.withLock { () -> Int in
            generation += 1
            return generation
        }
        let task = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            await self.run(generation: id)
        }
        lock.withLock { loop = task }
    }

    public func stop() {
        let task = lock.withLock { () -> Task<Void, Never>? in
            defer { loop = nil }
            return loop
        }
        task?.cancel()
    }

    /// Reads and locates one frame without touching the loop state (calibration screen).
    public func analyze(_ frame: CapturedFrame, config: BotConfig, near: Position?) async -> (MinimapGrid?, LocateResult?) {
        guard let grid = readGrid(frame, config: config) else { return (nil, nil) }
        if let near, let floor = try? await store.floor(near.z),
           let local = localizer.locateNear(grid, around: near, radius: 12, floor: floor) {
            return (grid, local)
        }
        return (grid, await globalSearch(grid, preferred: near?.z))
    }

    // MARK: - Loop

    private func isCurrent(_ id: Int) -> Bool {
        lock.withLock { generation == id }
    }

    private func run(generation id: Int) async {
        await log(mode == .walk ? "Cavebot iniciado" : "Rastreamento iniciado")
        while !Task.isCancelled && isCurrent(id) {
            let started = Date()
            let (script, config, hint) = lock.withLock { () -> (Script, BotConfig, Position?) in
                defer { pendingHint = nil }
                return (self.script, self.config, pendingHint)
            }
            if let hint { position = hint }
            await tick(script: script, config: config)
            let elapsed = Date().timeIntervalSince(started)
            try? await Task.sleep(nanoseconds: UInt64(max(0.02, config.tickInterval - elapsed) * 1_000_000_000))
        }
        guard isCurrent(id) || !isRunning else { return }
        await frames.stopReading(.cavebot)
        await publish(BotStatus(mode: nil, position: position, message: "Parado"))
        await log("Parado")
    }

    private func tick(script: Script, config: BotConfig) async {
        var status = BotStatus(mode: mode, position: position, waypointIndex: max(0, index))
        let frame: CapturedFrame
        do {
            // Another module's recent frame is reused, but never one from the previous tick.
            frame = try await frames.frame(for: .cavebot, every: config.tickInterval)
        } catch {
            status.message = error.localizedDescription
            await publish(status)
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            return
        }
        status.frame = frame

        guard config.minimapRect != nil else {
            status.message = "Calibre a área do minimapa"
            await publish(status)
            return
        }
        guard let grid = readGrid(frame, config: config) else {
            status.message = "Não consegui ler o minimapa"
            await publish(status)
            return
        }
        status.grid = grid

        guard let fix = await locate(grid) else {
            status.message = "Posição desconhecida"
            await publish(status)
            return
        }
        if fix.position != position { lastMove = Date() }
        position = fix.position
        status.position = fix.position
        status.score = fix.score

        if mode == .walk {
            walk(script: script, config: config, frame: frame, grid: grid, pos: fix.position, status: &status)
        } else {
            status.message = "Rastreando"
        }
        status.waypointIndex = max(0, index)
        await publish(status)
    }

    private func readGrid(_ frame: CapturedFrame, config: BotConfig) -> MinimapGrid? {
        guard let rect = config.minimapRect else { return nil }
        let grid = MinimapReader.read(
            image: frame.image, crop: frame.pixelRect(forPoints: rect), palette: store.palette,
            tileSize: config.tileSize, sizeHint: lastTileSize, playerOffset: (config.playerOffsetX, config.playerOffsetY)
        )
        lastTileSize = grid?.tileSize
        return grid
    }

    private func locate(_ grid: MinimapGrid) async -> LocateResult? {
        if let last = position {
            // Same floor first, then the floors stairs/ladders/holes lead to.
            for (dz, radius) in [(0, 12), (-1, 5), (1, 5), (-2, 5), (2, 5)] {
                let z = last.z + dz
                guard (0...15).contains(z), let floor = try? await store.floor(z),
                      let result = localizer.locateNear(grid, around: Position(x: last.x, y: last.y, z: z), radius: radius, floor: floor)
                else { continue }
                if dz == 0 || result.score >= 0.9 { return result }
            }
        }
        guard Date().timeIntervalSince(lastGlobalSearch) > 1.5 else { return nil }
        lastGlobalSearch = Date()
        let result = await globalSearch(grid, preferred: position?.z)
        if let result {
            await log("Posição encontrada: \(result.position) (\(Int(result.score * 100))%\(result.ambiguous ? ", ambígua" : ""))")
        }
        return result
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

    // MARK: - Walking

    private func resetWaypointState() {
        waypointStarted = Date()
        lastClick = .distantPast
        lastClickTarget = nil
        lastAction = .distantPast
        actionCount = 0
    }

    private func advance(_ script: Script) {
        index += 1
        if index >= script.waypoints.count { index = script.loop ? 0 : script.waypoints.count }
        resetWaypointState()
    }

    private func walk(script: Script, config: BotConfig, frame: CapturedFrame, grid: MinimapGrid, pos: Position, status: inout BotStatus) {
        let waypoints = script.waypoints
        guard !waypoints.isEmpty else {
            status.message = "Sem waypoints"
            return
        }
        if index < 0 {
            index = nearestWaypoint(to: pos, in: waypoints)
            resetWaypointState()
            logAsync("Começando pelo waypoint \(index + 1)")
        }
        if index >= waypoints.count {
            if script.loop {
                index = 0
            } else {
                status.message = "Script concluído"
                stop()
                return
            }
        }

        let wp = waypoints[index]
        let now = Date()

        if isReached(wp, pos: pos, waypoints: waypoints, now: now) {
            advance(script)
            status.message = "Waypoint \(index) alcançado"
            return
        }

        if pos.z != wp.position.z {
            handleFloorMismatch(pos: pos, script: script)
            status.message = "Andar diferente do waypoint"
            return
        }

        if now.timeIntervalSince(lastMove) > config.stuckTimeout && now.timeIntervalSince(waypointStarted) > config.stuckTimeout {
            logAsync("Preso no waypoint \(index + 1) — pulando")
            advance(script)
            return
        }

        switch wp.kind {
        case .walk, .stand, .floorChange:
            walkTowards(wp.position, adjacentOnly: false, pos: pos, grid: grid, frame: frame, config: config, status: &status)
            status.message = "Indo para waypoint \(index + 1)"
        case .use, .useWith:
            if pos.chebyshev(to: wp.position) > 1 {
                walkTowards(wp.position, adjacentOnly: true, pos: pos, grid: grid, frame: frame, config: config, status: &status)
                status.message = "Indo para waypoint \(index + 1)"
            } else if now.timeIntervalSince(lastAction) > 2.5 {
                performAction(wp, pos: pos, frame: frame, config: config)
                status.message = "Usando waypoint \(index + 1)"
            }
        }
    }

    private func isReached(_ wp: Waypoint, pos: Position, waypoints: [Waypoint], now: Date) -> Bool {
        let target = wp.position
        let changedFloor = pos.z != target.z && pos.chebyshev(to: target) <= 3
        switch wp.kind {
        case .walk:
            return pos.z == target.z && pos.chebyshev(to: target) <= max(0, wp.range)
        case .stand:
            return pos == target
        case .floorChange:
            return changedFloor
        case .use, .useWith:
            if changedFloor { return true }
            // Shovel and similar actions don't move the player; one use is enough when the
            // next waypoint stays on this floor.
            let next = waypoints[(index + 1) % waypoints.count]
            return actionCount > 0 && next.position.z == target.z && now.timeIntervalSince(lastAction) > 1.2
        }
    }

    /// The player is not on the current waypoint's floor: retry the floor change that led
    /// here, or jump to the next waypoint on the player's floor.
    private func handleFloorMismatch(pos: Position, script: Script) {
        let waypoints = script.waypoints
        let previousIndex = index > 0 ? index - 1 : (script.loop ? waypoints.count - 1 : -1)
        if previousIndex >= 0 {
            let previous = waypoints[previousIndex]
            if previous.position.z == pos.z && previous.kind != .walk && previous.kind != .stand {
                logAsync("Mudança de andar falhou — repetindo waypoint \(previousIndex + 1)")
                index = previousIndex
                resetWaypointState()
                return
            }
        }
        for step in 1...waypoints.count {
            let i = (index + step) % waypoints.count
            if waypoints[i].position.z == pos.z {
                logAsync("Pulando para waypoint \(i + 1) (andar \(pos.z))")
                index = i
                resetWaypointState()
                return
            }
        }
        logAsync("Nenhum waypoint no andar \(pos.z)")
    }

    private func walkTowards(_ goal: Position, adjacentOnly: Bool, pos: Position, grid: MinimapGrid, frame: CapturedFrame, config: BotConfig, status: inout BotStatus) {
        let now = Date()
        let idle = now.timeIntervalSince(lastMove) >= config.idleBeforeReclick
        let reachedIntermediate = lastClickTarget.map { $0 == pos } ?? false
        let shouldClick = lastClickTarget == nil
            || (idle && now.timeIntervalSince(lastClick) >= config.idleBeforeReclick)
            || reachedIntermediate
            || now.timeIntervalSince(lastClick) > 8
        status.clickTarget = lastClickTarget
        guard shouldClick, let floor = store.cached(pos.z) else { return }

        var target = goal
        if var path = Pathfinder.findPath(on: floor, from: pos, to: goal) {
            if adjacentOnly && path.count >= 2 { path.removeLast() }
            target = path.last!
            for (i, step) in path.enumerated() where i > 0 {
                if !grid.isVisible(dx: step.x - pos.x, dy: step.y - pos.y, margin: config.clickMargin) {
                    target = path[i - 1]
                    break
                }
            }
            status.path = path
        } else {
            target = clampToMinimap(goal, pos: pos, grid: grid, margin: config.clickMargin)
        }
        guard target != pos else { return }

        let pixel = grid.pixelCenter(dx: target.x - pos.x, dy: target.y - pos.y)
        if config.activateTibia { Input.activate(pid: frame.pid) }
        Input.click(at: frame.screenPoint(forPixel: pixel), button: .left, restoreCursor: config.restoreCursor)
        lastClick = now
        lastClickTarget = target
        status.clickTarget = target
    }

    private func clampToMinimap(_ goal: Position, pos: Position, grid: MinimapGrid, margin: Int) -> Position {
        let dx = goal.x - pos.x, dy = goal.y - pos.y
        let maxX = Double(dx >= 0 ? grid.cols - 1 - margin - grid.playerCol : grid.playerCol - margin)
        let maxY = Double(dy >= 0 ? grid.rows - 1 - margin - grid.playerRow : grid.playerRow - margin)
        let f = min(1, dx == 0 ? 1 : maxX / Double(abs(dx)), dy == 0 ? 1 : maxY / Double(abs(dy)))
        return pos.offset(dx: Int(Double(dx) * f), dy: Int(Double(dy) * f))
    }

    private func performAction(_ wp: Waypoint, pos: Position, frame: CapturedFrame, config: BotConfig) {
        guard let game = config.gameRect else {
            logAsync("Calibre a área do jogo para usar waypoints de ação")
            return
        }
        let dx = wp.position.x - pos.x, dy = wp.position.y - pos.y
        let tileW = game.width / 15, tileH = game.height / 11
        let point = CGPoint(
            x: frame.windowFrame.minX + game.minX + (7.5 + Double(dx)) * tileW,
            y: frame.windowFrame.minY + game.minY + (5.5 + Double(dy)) * tileH
        )
        if config.activateTibia { Input.activate(pid: frame.pid) }
        if wp.kind == .useWith {
            guard let hotkey = wp.hotkey, Input.press(hotkey) else {
                logAsync("Hotkey inválida no waypoint \(index + 1)")
                return
            }
            usleep(200_000)
            Input.click(at: point, button: .left, restoreCursor: config.restoreCursor)
        } else {
            Input.click(at: point, button: config.useButton, restoreCursor: config.restoreCursor)
        }
        lastAction = Date()
        actionCount += 1
    }

    private func nearestWaypoint(to pos: Position, in waypoints: [Waypoint]) -> Int {
        let sameFloor = waypoints.indices.filter { waypoints[$0].position.z == pos.z }
        let pool = sameFloor.isEmpty ? Array(waypoints.indices) : sameFloor
        return pool.min { waypoints[$0].position.chebyshev(to: pos) < waypoints[$1].position.chebyshev(to: pos) } ?? 0
    }

    // MARK: - Reporting

    private func publish(_ status: BotStatus) async {
        guard let onStatus else { return }
        await MainActor.run { onStatus(status) }
    }

    private func log(_ message: String) async {
        guard message != lastLog, let onLog else { return }
        lastLog = message
        await MainActor.run { onLog(message) }
    }

    private func logAsync(_ message: String) {
        guard let onLog else { return }
        Task { @MainActor in onLog(message) }
    }
}
