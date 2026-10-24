import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

private let tibiaPID: pid_t = 42

/// Gives a screenshot of the bars (HP 95.5%, Mana 100%) as Tibia's window, or fails like a
/// minimized or closed client.
private struct FakeTibia: FrameCapturing {
    let image: CGImage?

    func capture() async throws -> CapturedFrame {
        guard let image else { throw CaptureError.windowNotFound }
        return CapturedFrame(image: image, windowFrame: .zero, scale: 1, pid: tibiaPID)
    }
}

/// What the Healer showed and logged, and the keys it got through to Tibia.
private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _statuses: [HealerStatus] = []
    private var _logs: [String] = []
    private var _attempts = 0
    private var _pressed: [String] = []

    var statuses: [HealerStatus] { lock.withLock { _statuses } }
    var logs: [String] { lock.withLock { _logs } }
    var attempts: Int { lock.withLock { _attempts } }
    var pressed: [String] { lock.withLock { _pressed } }

    func status(_ status: HealerStatus) { lock.withLock { _statuses.append(status) } }
    func log(_ text: String) { lock.withLock { _logs.append(text) } }

    /// Sends the key only when the focus guard still holds at the moment of sending.
    func press(_ hotkey: String, _ stillFocused: () -> Bool) -> Bool {
        lock.withLock { _attempts += 1 }
        guard stillFocused() else { return false }
        lock.withLock { _pressed.append(hotkey) }
        return true
    }
}

/// The app in front for each call, then `rest` forever.
private final class FrontmostSequence: @unchecked Sendable {
    private let lock = NSLock()
    private var queue: [pid_t?]
    private let rest: pid_t?

    init(_ queue: [pid_t?], then rest: pid_t?) {
        self.queue = queue
        self.rest = rest
    }

    func next() -> pid_t? {
        lock.withLock { queue.isEmpty ? rest : queue.removeFirst() }
    }
}

private func makeHealer(image: CGImage?, frontmost: FrontmostSequence = FrontmostSequence([], then: tibiaPID), rules: [CureRule] = [], cooldown: TimeInterval = 1) -> (Healer, Recorder) {
    let recorder = Recorder()
    let healer = Healer(frames: FrameSource(capturer: FakeTibia(image: image)), keyboard: { recorder.press($0, $1) }, frontmostPID: { frontmost.next() })
    var config = BotConfig()
    config.healer.rules = rules
    config.healer.spellCooldown = cooldown
    config.healer.interval = 0.05
    healer.update(config: config)
    healer.onStatus = { recorder.status($0) }
    healer.onLog = { recorder.log($0) }
    return (healer, recorder)
}

private func eventually(timeout: TimeInterval = 3, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { return false }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return true
}

@Test func minimizedTibiaShowsBarsNotFoundAndLogsTheReasonOnce() async {
    let (healer, recorder) = makeHealer(image: nil)
    healer.start()
    // Two steps (0.5 s apart after a failed capture), so a repeated log line would show.
    #expect(await eventually { recorder.statuses.count >= 2 })
    healer.stop()

    #expect(recorder.statuses.prefix(2).allSatisfy { $0.state == .barsNotFound && $0.message == "barras não encontradas" })
    #expect(recorder.logs.filter { $0.contains("Janela do Tibia não encontrada") }.count == 1)
    #expect(recorder.logs.filter { $0 == "Healer: barras não encontradas" }.count == 1)
}

@Test func focusLostWhileWaitingToPressSkipsThePressWithoutStartingTheCooldown() async throws {
    // In front at the reading, gone when the key's turn comes (after a Cavebot click), back after.
    let frontmost = FrontmostSequence([tibiaPID, 7], then: tibiaPID)
    let (healer, recorder) = makeHealer(
        image: try fixture("barras-23.22.32"), frontmost: frontmost,
        rules: [CureRule(resource: .hp, below: 101, hotkey: "2", channel: .spell)], cooldown: 60
    )
    healer.start()
    // With the cooldown started by the skipped press, the next one would wait a minute.
    #expect(await eventually { !recorder.pressed.isEmpty })
    healer.stop()

    #expect(recorder.attempts == 2)
    #expect(recorder.pressed == ["2"])
}

@Test func restartedHealerReportsAsAFreshRun() async throws {
    let (healer, recorder) = makeHealer(image: nil)
    healer.start()
    #expect(await eventually { recorder.logs.contains { $0.contains("Janela do Tibia não encontrada") } })
    // Restarting mid-run: the new run logs its state again, the old one stops reporting.
    healer.start()
    #expect(await eventually { recorder.logs.filter { $0.contains("Janela do Tibia não encontrada") }.count == 2 })
    healer.stop()
    #expect(await eventually { recorder.logs.contains("Healer desligado") })

    #expect(recorder.logs.filter { $0 == "Healer ligado" }.count == 2)
    #expect(recorder.logs.filter { $0 == "Healer desligado" }.count == 1)
    #expect(recorder.statuses.last?.state == .off)
}
