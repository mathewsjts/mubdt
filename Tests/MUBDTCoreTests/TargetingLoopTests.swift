import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

private let tibiaPID: pid_t = 42

/// Gives each image in turn as Tibia's window (the last one forever), at `scale` pixels per point
/// with the window at (100, 50) on screen; no image is a minimized or closed client.
private final class FakeTibia: FrameCapturing, @unchecked Sendable {
    private let lock = NSLock()
    private var images: [CGImage]
    let scale: CGFloat

    init(_ images: [CGImage], scale: CGFloat = 2) {
        self.images = images
        self.scale = scale
    }

    static let windowOrigin = CGPoint(x: 100, y: 50)

    func capture() async throws -> CapturedFrame {
        let image = lock.withLock { images.count > 1 ? images.removeFirst() : images.first }
        guard let image else { throw CaptureError.windowNotFound }
        let frame = CGRect(origin: Self.windowOrigin, size: CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale))
        return CapturedFrame(image: image, windowFrame: frame, scale: scale, pid: tibiaPID)
    }
}

/// What the Targeting showed and logged, and the keys and clicks it got through to Tibia.
private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _statuses: [TargetingStatus] = []
    private var _logs: [String] = []
    private var _clicks: [CGPoint] = []
    private var _clickAttempts = 0
    private var _pressed: [String] = []

    var statuses: [TargetingStatus] { lock.withLock { _statuses } }
    var logs: [String] { lock.withLock { _logs } }
    var clicks: [CGPoint] { lock.withLock { _clicks } }
    var clickAttempts: Int { lock.withLock { _clickAttempts } }
    var pressed: [String] { lock.withLock { _pressed } }

    func status(_ status: TargetingStatus) { lock.withLock { _statuses.append(status) } }
    func log(_ text: String) { lock.withLock { _logs.append(text) } }

    /// Sends the key only when the focus guard still holds at the moment of sending.
    func press(_ hotkey: String, _ stillFocused: () -> Bool) -> Bool {
        guard stillFocused() else { return false }
        lock.withLock { _pressed.append(hotkey) }
        return true
    }

    func click(_ point: CGPoint, _ stillFocused: () -> Bool) -> Bool {
        lock.withLock { _clickAttempts += 1 }
        guard stillFocused() else { return false }
        lock.withLock { _clicks.append(point) }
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

/// An Área do jogo away from the fixtures' Battle List; nothing is read in it.
private let someGameArea = CGRect(x: 0, y: 0, width: 150, height: 110)

private func makeTargeting(_ tibia: FakeTibia, frontmost: FrontmostSequence = FrontmostSequence([], then: tibiaPID), gameRect: CGRect? = someGameArea) -> (Targeting, Recorder) {
    let recorder = Recorder()
    let targeting = Targeting(
        frames: FrameSource(capturer: tibia),
        keyboard: { recorder.press($0, $1) },
        mouse: { point, _, stillFocused in recorder.click(point, stillFocused) },
        frontmostPID: { frontmost.next() }
    )
    var config = BotConfig()
    config.gameRect = gameRect
    config.targeting.interval = 0.05
    targeting.update(config: config)
    targeting.onStatus = { recorder.status($0) }
    targeting.onLog = { recorder.log($0) }
    return (targeting, recorder)
}

/// Generous: each step reads every screen element, slow in a debug build next to other tests.
private func eventually(timeout: TimeInterval = 15, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { return false }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return true
}

@Test func targetingWithoutGameAreaRefusesToStart() async throws {
    let (targeting, _) = makeTargeting(FakeTibia([try fixture("battle-list-13.35.22")]), gameRect: nil)

    #expect(throws: TargetingError.noGameArea) { try targeting.start() }
    #expect(!targeting.isRunning)
    #expect(TargetingError.noGameArea.localizedDescription == "Calibre a Área do jogo para ligar o Targeting")
}

/// Where `rect` (captured pixels) is on screen, with the fake window at 2 pixels per point.
private func onScreen(_ rect: CGRect) -> CGRect {
    CGRect(x: FakeTibia.windowOrigin.x + rect.minX / 2, y: FakeTibia.windowOrigin.y + rect.minY / 2, width: rect.width / 2, height: rect.height / 2)
}

@Test func targetingClicksTheFirstEntryOnScreenAndLogsItsStateOnce() async throws {
    // "13.35.22": one Criatura in the Battle List, not the Alvo yet.
    let image = try fixture("battle-list-13.35.22")
    let entry = try #require(BattleListReader.read(image: image)?.entries.first)
    let (targeting, recorder) = makeTargeting(FakeTibia([image]))
    try targeting.start()
    #expect(await eventually { recorder.statuses.count >= 3 })
    #expect(targeting.isBusy)
    targeting.stop()
    #expect(await eventually { recorder.logs.contains("Targeting desligado") })

    let click = try #require(recorder.clicks.first)
    #expect(onScreen(entry.rect).contains(click))
    #expect(recorder.logs.first == "Targeting ligado")
    #expect(recorder.logs.contains("Targeting atacou a entrada 1 da Battle List"))
    #expect(recorder.logs.filter { $0 == "Targeting: Escolhendo Alvo" }.count == 1)
    #expect(recorder.statuses.last?.state == .off)
    #expect(!targeting.isBusy)
}

@Test func targetingOutOfFocusClicksNothingButStaysBusy() async throws {
    let (targeting, recorder) = makeTargeting(FakeTibia([try fixture("battle-list-13.35.22")]), frontmost: FrontmostSequence([], then: 7))
    try targeting.start()
    #expect(await eventually { recorder.statuses.count >= 2 })
    // The Cavebot doesn't walk over a fight because Tibia lost focus.
    #expect(targeting.isBusy)
    targeting.stop()

    #expect(recorder.clickAttempts == 0)
    #expect(recorder.statuses.prefix(2).allSatisfy { $0.state == .outOfFocus })
    #expect(recorder.logs.filter { $0 == "Targeting: Tibia fora de foco" }.count == 1)
}

@Test func focusLostWhileWaitingToClickSkipsTheClickAndTriesAgain() async throws {
    // In front at the reading, gone when the click's turn comes (after a Cavebot click), back after.
    let frontmost = FrontmostSequence([tibiaPID, 7], then: tibiaPID)
    let (targeting, recorder) = makeTargeting(FakeTibia([try fixture("battle-list-13.35.22")]), frontmost: frontmost)
    try targeting.start()
    #expect(await eventually { !recorder.clicks.isEmpty })
    targeting.stop()

    // Only the first click was skipped; only the clicks that went out are in the Log.
    let clicks = recorder.clicks.count
    #expect(recorder.clickAttempts == clicks + 1)
    #expect(await eventually { recorder.logs.filter { $0 == "Targeting atacou a entrada 1 da Battle List" }.count == clicks })
}

/// `image` drawn at `x` (pixels from the left) in a wider dark window.
private func window(with image: CGImage, atX x: Int) throws -> CGImage {
    let width = 900, height = image.height
    let ctx = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ))
    ctx.setFillColor(CGColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.draw(image, in: CGRect(x: x, y: 0, width: image.width, height: image.height))
    return try #require(ctx.makeImage())
}

@Test func battleListMovedToAnotherPlaceIsFoundAgain() async throws {
    // "14.04.45": the Alvo and three more Criaturas. The window is moved after the first frame:
    // the area where it was is empty now, which must not read as "no Criaturas".
    let battleList = try fixture("battle-list-14.04.45")
    let (targeting, recorder) = makeTargeting(FakeTibia([try window(with: battleList, atX: 0), try window(with: battleList, atX: 460)]))
    try targeting.start()
    #expect(await eventually { recorder.statuses.count >= 4 })
    targeting.stop()

    #expect(recorder.statuses.prefix(4).allSatisfy { $0.state == .attacking && $0.busy })
}
