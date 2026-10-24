import CoreGraphics
import Foundation

/// Reads the HP and Mana bars every `HealerConfig.interval` and presses the hotkeys of the
/// Regras de cura. Starts and stops on its own, with or without the Cavebot, sharing its frames.
public final class Healer: @unchecked Sendable {
    public var onStatus: (@MainActor (HealerStatus) -> Void)?
    public var onLog: (@MainActor (String) -> Void)?
    /// Each frame the Healer read, for the live readout of the Calibração tab.
    public var onFrame: (@MainActor (CapturedFrame) -> Void)?

    private let frames: FrameSource
    private let keyboard: @Sendable (String, () -> Bool) -> Bool
    private let frontmostPID: @Sendable () -> pid_t?
    private let lock = NSLock()
    private var config = BotConfig()
    private var loop: Task<Void, Never>?
    private var generation = 0

    /// - Parameters:
    ///   - keyboard: presses a hotkey on the frontmost app, only if the condition given still
    ///     holds when the key goes out (after any click or key of another module ahead of it).
    ///   - frontmostPID: the app in front; Tibia is "in focus" when it's the frame's app.
    public init(
        frames: FrameSource,
        keyboard: @escaping @Sendable (String, () -> Bool) -> Bool = { Input.press($0, if: $1) },
        frontmostPID: @escaping @Sendable () -> pid_t? = { FrontmostApp.shared.pid }
    ) {
        self.frames = frames
        self.keyboard = keyboard
        self.frontmostPID = frontmostPID
    }

    public var isRunning: Bool { lock.withLock { loop != nil } }

    /// Uses `healer` and the bars selected by hand (`vitalsAreas`).
    public func update(config: BotConfig) { lock.withLock { self.config = config } }

    /// Starts a new run; a run already going stops reporting and ends at its next check.
    public func start() {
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

    public func stop() {
        let task = lock.withLock { () -> Task<Void, Never>? in
            defer { loop = nil }
            return loop
        }
        task?.cancel()
    }

    // MARK: - Loop

    /// State of one run, owned by its task: a restart starts over with a new one.
    private struct Run {
        let id: Int
        /// Last state and capture error logged, so each is logged once, not at every reading.
        var lastLog = ""
        var lastError: String?
        /// Bars found in an earlier frame: reading known areas is much cheaper than finding them.
        var cachedAreas: VitalsAreas?
    }

    private func isCurrent(_ id: Int) -> Bool {
        lock.withLock { generation == id }
    }

    private func run(generation id: Int) async {
        var run = Run(id: id)
        await log("Healer ligado", run: &run)
        // Tibia's pid in the frame being handled, for the focus check right before each key.
        let tibia = PIDBox()
        // Cooldowns start over with each start.
        var decision = HealerDecision(
            keyboard: { [keyboard, frontmostPID] hotkey in keyboard(hotkey) { frontmostPID() == tibia.pid } },
            clock: { Date() }
        )
        while !Task.isCancelled && isCurrent(id) {
            let started = Date()
            let config = lock.withLock { self.config }
            let interval = max(0.05, config.healer.interval)
            var status: HealerStatus
            var captureFailed = false
            do {
                // A recent frame of the Cavebot is reused, never one from the previous step.
                let frame = try await frames.frame(for: .healer, every: interval)
                run.lastError = nil
                tibia.pid = frame.pid
                let reading = read(frame.image, manualAreas: config.vitalsAreas, run: &run)
                status = decision.step(reading: reading, tibiaFocused: frontmostPID() == frame.pid, config: config.healer)
                if isCurrent(id), let onFrame { await MainActor.run { onFrame(frame) } }
            } catch {
                // Minimized or closed client: for the player, the bars just aren't there.
                status = HealerStatus(state: .barsNotFound)
                captureFailed = true
                let reason = error.localizedDescription
                if reason != run.lastError {
                    run.lastError = reason
                    await logAlways("Healer: \(reason)")
                }
            }
            for rule in status.fired {
                await logAlways("Healer apertou \(rule.hotkey): \(rule.summary)")
            }
            // A run replaced by a restart no longer reports its state.
            guard isCurrent(id) else { break }
            await log(status.message, run: &run)
            await publish(status)
            let pause = captureFailed ? 0.5 : interval
            let elapsed = Date().timeIntervalSince(started)
            try? await Task.sleep(nanoseconds: UInt64(max(0.02, pause - elapsed) * 1_000_000_000))
        }
        guard isCurrent(id) || !isRunning else { return }
        await frames.stopReading(.healer)
        await publish(HealerStatus(state: .off))
        await log("Healer desligado", run: &run)
    }

    /// Bars selected by hand when there are any; otherwise the bars found in an earlier frame,
    /// found again when they no longer read.
    private func read(_ image: CGImage, manualAreas: VitalsAreas?, run: inout Run) -> VitalsReading? {
        if let manualAreas { return VitalsReader.read(image: image, areas: manualAreas) }
        if let cached = run.cachedAreas, let reading = VitalsReader.read(image: image, areas: cached) { return reading }
        let reading = VitalsReader.read(image: image)
        run.cachedAreas = reading?.areas
        return reading
    }

    // MARK: - Reporting

    private func publish(_ status: HealerStatus) async {
        guard let onStatus else { return }
        await MainActor.run { onStatus(status) }
    }

    /// Logs a state of the Healer once, not at every reading.
    private func log(_ message: String, run: inout Run) async {
        guard message != run.lastLog else { return }
        run.lastLog = message
        await logAlways(message.hasPrefix("Healer") ? message : "Healer: \(message)")
    }

    private func logAlways(_ message: String) async {
        guard let onLog else { return }
        await MainActor.run { onLog(message) }
    }
}

/// The pid the focus check compares with, set by the loop and read when a key goes out.
private final class PIDBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: pid_t = 0

    var pid: pid_t {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}
