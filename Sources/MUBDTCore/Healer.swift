import AppKit
import Foundation

/// Reads the HP and Mana bars every `HealerConfig.interval` and presses the hotkeys of the
/// Regras de cura. Starts and stops on its own, with or without the Cavebot, sharing its frames.
public final class Healer: @unchecked Sendable {
    public var onStatus: (@MainActor (HealerStatus) -> Void)?
    public var onLog: (@MainActor (String) -> Void)?

    private let frames: FrameSource
    private let keyboard: @Sendable (String) -> Bool
    private let frontmostPID: @Sendable () -> pid_t?
    private let lock = NSLock()
    private var config = BotConfig()
    private var loop: Task<Void, Never>?
    private var generation = 0

    // Loop state, only touched from the loop task.
    private var lastLog = ""
    /// Bars found in an earlier frame: reading known areas is much cheaper than finding them.
    private var cachedAreas: VitalsAreas?

    /// - Parameters:
    ///   - keyboard: presses a hotkey on the frontmost app.
    ///   - frontmostPID: the app in front; Tibia is "in focus" when it's the frame's app.
    public init(
        frames: FrameSource,
        keyboard: @escaping @Sendable (String) -> Bool = { Input.press($0) },
        frontmostPID: @escaping @Sendable () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    ) {
        self.frames = frames
        self.keyboard = keyboard
        self.frontmostPID = frontmostPID
    }

    public var isRunning: Bool { lock.withLock { loop != nil } }

    /// Uses `healer` and the bars selected by hand (`vitalsAreas`).
    public func update(config: BotConfig) { lock.withLock { self.config = config } }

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

    private func isCurrent(_ id: Int) -> Bool {
        lock.withLock { generation == id }
    }

    private func run(generation id: Int) async {
        await log("Healer ligado")
        // Cooldowns start over with each start.
        var decision = HealerDecision(keyboard: keyboard, clock: { Date() })
        while !Task.isCancelled && isCurrent(id) {
            let started = Date()
            let config = lock.withLock { self.config }
            let interval = max(0.05, config.healer.interval)
            var status: HealerStatus
            do {
                // A recent frame of the Cavebot is reused, never one from the previous step.
                let frame = try await frames.frame(for: .healer, every: interval)
                let reading = read(frame.image, manualAreas: config.vitalsAreas)
                status = decision.step(reading: reading, tibiaFocused: frontmostPID() == frame.pid, config: config.healer)
            } catch {
                status = HealerStatus(message: error.localizedDescription)
            }
            for rule in status.fired {
                await logAlways("Healer apertou \(rule.hotkey): \(rule.summary)")
            }
            await log(status.message)
            await publish(status)
            let pause = status.hp == nil && status.message != HealerDecision.barsNotFound ? 0.5 : interval
            let elapsed = Date().timeIntervalSince(started)
            try? await Task.sleep(nanoseconds: UInt64(max(0.02, pause - elapsed) * 1_000_000_000))
        }
        guard isCurrent(id) || !isRunning else { return }
        await frames.stopReading(.healer)
        await publish(HealerStatus(message: "Desligado"))
        await log("Healer desligado")
    }

    /// Bars selected by hand when there are any; otherwise the bars found in an earlier frame,
    /// found again when they no longer read.
    private func read(_ image: CGImage, manualAreas: VitalsAreas?) -> VitalsReading? {
        if let manualAreas { return VitalsReader.read(image: image, areas: manualAreas) }
        if let cachedAreas, let reading = VitalsReader.read(image: image, areas: cachedAreas) { return reading }
        let reading = VitalsReader.read(image: image)
        cachedAreas = reading?.areas
        return reading
    }

    // MARK: - Reporting

    private func publish(_ status: HealerStatus) async {
        guard let onStatus else { return }
        await MainActor.run { onStatus(status) }
    }

    /// Logs a state of the Healer once, not at every reading.
    private func log(_ message: String) async {
        guard message != lastLog else { return }
        lastLog = message
        await logAlways(message.hasPrefix("Healer") ? message : "Healer: \(message)")
    }

    private func logAlways(_ message: String) async {
        guard let onLog else { return }
        await MainActor.run { onLog(message) }
    }
}
