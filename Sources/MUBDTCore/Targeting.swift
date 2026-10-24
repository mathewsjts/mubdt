import CoreGraphics
import Foundation

/// Why the Targeting didn't start.
public enum TargetingError: LocalizedError, Equatable {
    /// The Criaturas, the Alvo and the Corpos com loot are read in the Área do jogo.
    case noGameArea

    public var errorDescription: String? {
        switch self {
        case .noGameArea: "Calibre a Área do jogo para ligar o Targeting"
        }
    }
}

/// Reads the Battle List, the Área do jogo and the Harmonia every `TargetingConfig.interval`,
/// attacks the Criaturas and casts the Regras de ataque. Starts and stops on its own, with or
/// without the Cavebot, sharing its frames; while it has work, the Cavebot waits (`isBusy`).
public final class Targeting: @unchecked Sendable {
    public var onStatus: (@MainActor (TargetingStatus) -> Void)?
    public var onLog: (@MainActor (String) -> Void)?
    /// Each frame the Targeting read, for the live readout of the Calibração tab.
    public var onFrame: (@MainActor (CapturedFrame) -> Void)?

    private let frames: FrameSource
    private let keyboard: @Sendable (String, () -> Bool) -> Bool
    private let mouse: @Sendable (CGPoint, Bool, () -> Bool) -> Bool
    private let frontmostPID: @Sendable () -> pid_t?
    private let lock = NSLock()
    private var config = BotConfig()
    private var loop: Task<Void, Never>?
    private var generation = 0
    private var busy = false
    private var store: MapStore?
    private var followedPosition: @Sendable () -> FollowedPosition = { .notFollowing }

    /// The character's position from a module that already follows it on the minimap.
    public enum FollowedPosition: Sendable {
        /// Nobody follows it: the Targeting locates the character itself.
        case notFollowing
        /// Followed (the Cavebot while it runs): this position, nil while it's lost.
        case following(Position?)
    }

    /// - Parameters:
    ///   - keyboard: presses a hotkey on the frontmost app, only if the condition given still
    ///     holds when the key goes out (after any click or key of another module ahead of it).
    ///   - mouse: left-clicks a screen point (putting the cursor back when the `Bool` says so), on
    ///     the same terms.
    ///   - frontmostPID: the app in front; Tibia is "in focus" when it's the frame's app. Tibia is
    ///     never brought to the front.
    public init(
        frames: FrameSource,
        keyboard: @escaping @Sendable (String, () -> Bool) -> Bool = { Input.press($0, if: $1) },
        mouse: @escaping @Sendable (CGPoint, Bool, () -> Bool) -> Bool = { Input.click(at: $0, button: .left, restoreCursor: $1, if: $2) },
        frontmostPID: @escaping @Sendable () -> pid_t? = { FrontmostApp.shared.pid }
    ) {
        self.frames = frames
        self.keyboard = keyboard
        self.mouse = mouse
        self.frontmostPID = frontmostPID
    }

    public var isRunning: Bool { lock.withLock { loop != nil } }

    /// Whether the last step found work (an Alvo, a Criatura to attack, a Corpo com loot): while
    /// it does, the Cavebot doesn't walk. False while off.
    public var isBusy: Bool { lock.withLock { busy } }

    /// Uses `targeting`, the Área do jogo (`gameRect`), `restoreCursor` and the bars selected by
    /// hand (`vitalsAreas`).
    public func update(config: BotConfig) { lock.withLock { self.config = config } }

    /// The map the character is located on (minimap calibration of `config`), and where another
    /// module has it (the Cavebot while it runs), so it isn't located twice. Without a map, the
    /// A* check is skipped and the Criaturas ignoradas are remembered by sqm of the screen.
    public func update(map store: MapStore?, followedPosition: @escaping @Sendable () -> FollowedPosition = { .notFollowing }) {
        lock.withLock {
            self.store = store
            self.followedPosition = followedPosition
        }
    }

    /// Starts a new run; a run already going stops reporting and ends at its next check.
    /// - Throws: `TargetingError.noGameArea` without the Área do jogo; nothing starts.
    public func start() throws {
        guard lock.withLock({ config.gameRect }) != nil else { throw TargetingError.noGameArea }
        stop()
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

    /// No longer busy at once, so the Cavebot walks again; the run ends at its next check.
    public func stop() {
        let task = lock.withLock { () -> Task<Void, Never>? in
            defer {
                loop = nil
                busy = false
            }
            return loop
        }
        task?.cancel()
    }

    // MARK: - Loop

    /// State of one run, owned by its task: a restart starts over with a new one.
    private struct Run {
        /// Last state and capture error logged, so each is logged once, not at every reading.
        var lastLog = ""
        var lastError: String?
        var battleList = Finder<CGRect, BattleListReading>()
        var harmony = Finder<CGRect, HarmonyReading>()
        var vitals = Finder<VitalsAreas, VitalsReading>()
        /// Follows the character on the minimap while no other module does.
        var tracker: MinimapTracker?
    }

    /// Something found by searching the whole window (the Battle List, the Harmonia, the bars):
    /// read in the area selected by hand when there is one; else in the area it was found in an
    /// earlier frame, while it's still there, which is much cheaper than finding it; else
    /// searched again. A search that finds nothing is retried once a second rather than at every
    /// reading: it costs about a tenth of a second, and a Knight never has a Harmonia.
    struct Finder<Area, Reading> {
        static var retry: TimeInterval { 1 }
        private var found: Area?
        private var failedAt: Date?

        /// - Parameters:
        ///   - manual: the area selected by hand.
        ///   - stillThere: whether what was found is still in its area (the Battle List's header).
        ///   - area: where a reading was found.
        ///   - read: reads in an area, or searches the whole window when given nil.
        mutating func read(manual: Area?, now: Date = Date(), stillThere: (Area) -> Bool = { _ in true }, area: (Reading) -> Area, _ read: (Area?) -> Reading?) -> Reading? {
            if let manual { return read(manual) }
            if let found, stillThere(found), let reading = read(found) { return reading }
            if let failedAt, now.timeIntervalSince(failedAt) < Self.retry { return nil }
            let reading = read(nil)
            found = reading.map(area)
            failedAt = reading == nil ? now : nil
            return reading
        }
    }

    private func isCurrent(_ id: Int) -> Bool {
        lock.withLock { generation == id }
    }

    private func run(generation id: Int) async {
        var run = Run()
        await log("Targeting ligado", run: &run)
        // The frame being handled: Tibia's pid for the focus check right before each key or
        // click, and where its pixels are on screen.
        let window = WindowBox()
        // Alvo, Criaturas ignoradas and cooldowns start over with each start.
        var decision = TargetingDecision(
            keyboard: { [keyboard, frontmostPID] hotkey in
                keyboard(hotkey) { window.frame.map { frontmostPID() == $0.pid } ?? false }
            },
            mouse: { [mouse, frontmostPID] pixel in
                guard let frame = window.frame else { return false }
                return mouse(frame.screenPoint(forPixel: pixel), window.restoreCursor) { frontmostPID() == frame.pid }
            },
            clock: { Date() }
        )
        while !Task.isCancelled && isCurrent(id) {
            let started = Date()
            let config = lock.withLock { self.config }
            let interval = max(0.05, config.targeting.interval)
            var status: TargetingStatus
            var captureFailed = false
            do {
                // A recent frame of another module is reused, never one from the previous step.
                let frame = try await frames.frame(for: .targeting, every: interval)
                run.lastError = nil
                window.frame = frame
                window.restoreCursor = config.restoreCursor
                var reading = read(frame, config: config, run: &run)
                (reading.position, reading.floor) = await locate(frame, config: config, run: &run)
                status = decision.step(reading: reading, tibiaFocused: frontmostPID() == frame.pid, config: config.targeting)
                if isCurrent(id), let onFrame { await MainActor.run { onFrame(frame) } }
            } catch {
                // Minimized or closed client: for the player, the Battle List just isn't there.
                status = TargetingStatus(state: .battleListNotFound)
                captureFailed = true
                let reason = error.localizedDescription
                if reason != run.lastError {
                    run.lastError = reason
                    await logAlways("Targeting: \(reason)")
                }
            }
            for action in status.actions {
                await logAlways(action.summary)
            }
            // A run replaced by a restart, or stopped, no longer reports its state.
            let current = lock.withLock { () -> Bool in
                guard generation == id, loop != nil else { return false }
                busy = status.busy
                return true
            }
            guard current else { break }
            await log(status.message, run: &run)
            await publish(status)
            let pause = captureFailed ? 0.5 : interval
            let elapsed = Date().timeIntervalSince(started)
            try? await Task.sleep(nanoseconds: UInt64(max(0.02, pause - elapsed) * 1_000_000_000))
        }
        guard isCurrent(id) || !isRunning else { return }
        await frames.stopReading(.targeting)
        await publish(TargetingStatus(state: .off))
        await log("Targeting desligado", run: &run)
    }

    // MARK: - Reading

    /// Reads the frame as `TargetingReadout.read` does, remembering where the Battle List, the
    /// Harmonia and the bars were found; the Mana for the Regras de ataque is read like the
    /// Healer reads it.
    private func read(_ frame: CapturedFrame, config: BotConfig, run: inout Run) -> TargetingReading {
        let image = frame.image
        let areas = TargetingAreas(config: config, frame: frame)
        let readout = TargetingReadout.read(
            image: image, gameArea: areas.game,
            battleList: {
                // Without the header, the area left by a moved window would read as "no
                // Criaturas" and let the Cavebot walk in the middle of a fight.
                run.battleList.read(manual: areas.battleList,
                                    stillThere: { BattleListReader.hasHeader(image: image, atTopOf: $0) },
                                    area: \.area) { BattleListReader.read(image: image, area: $0) }
            },
            harmony: {
                run.harmony.read(manual: areas.harmony, area: \.area) { HarmonyReader.read(image: image, area: $0) }
            }
        )
        let vitals = run.vitals.read(manual: config.vitalsAreas, area: \.areas) { VitalsReader.read(image: image, areas: $0) }
        return TargetingReading(readout: readout, mana: vitals?.mana)
    }

    /// The character on the map, for the A* check and to remember Criaturas ignoradas and corpses
    /// by map sqm: where the Cavebot has it while it runs, else found here on the minimap the same way.
    private func locate(_ frame: CapturedFrame, config: BotConfig, run: inout Run) async -> (Position?, FloorMap?) {
        let (store, followed) = lock.withLock { (self.store, self.followedPosition()) }
        guard let store else { return (nil, nil) }
        let position: Position?
        if case let .following(followedPosition) = followed {
            position = followedPosition
            run.tracker = nil
        } else {
            if run.tracker?.store !== store { run.tracker = MinimapTracker(store: store) }
            if let tracker = run.tracker, let grid = tracker.readGrid(frame, config: config) {
                position = await tracker.locate(grid)?.fix.position
            } else {
                position = nil
            }
        }
        return (position, position.flatMap { store.cached($0.z) })
    }

    // MARK: - Reporting

    private func publish(_ status: TargetingStatus) async {
        guard let onStatus else { return }
        await MainActor.run { onStatus(status) }
    }

    /// Logs a state of the Targeting once, not at every reading.
    private func log(_ message: String, run: inout Run) async {
        guard message != run.lastLog else { return }
        run.lastLog = message
        await logAlways(message.hasPrefix("Targeting") ? message : "Targeting: \(message)")
    }

    private func logAlways(_ message: String) async {
        guard let onLog else { return }
        await MainActor.run { onLog(message) }
    }
}

/// The frame being handled, set by the loop and read when a key or click goes out.
private final class WindowBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _frame: CapturedFrame?
    private var _restoreCursor = true

    var frame: CapturedFrame? {
        get { lock.withLock { _frame } }
        set { lock.withLock { _frame = newValue } }
    }

    var restoreCursor: Bool {
        get { lock.withLock { _restoreCursor } }
        set { lock.withLock { _restoreCursor = newValue } }
    }
}
