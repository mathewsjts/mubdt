import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

/// Fake capturer: numbers each capture through the frame's `pid` and records overlapping calls.
private final class FakeCapturer: FrameCapturing, @unchecked Sendable {
    private let lock = NSLock()
    private let delay: UInt64
    private var active = 0
    private var _count = 0
    private var _maxConcurrent = 0
    private var failNext = false

    init(delayMilliseconds: UInt64 = 0) { delay = delayMilliseconds * 1_000_000 }

    var count: Int { lock.withLock { _count } }
    var maxConcurrent: Int { lock.withLock { _maxConcurrent } }
    func failNextCapture() { lock.withLock { failNext = true } }

    func capture() async throws -> CapturedFrame {
        let (n, fail) = lock.withLock { () -> (Int, Bool) in
            active += 1
            _maxConcurrent = max(_maxConcurrent, active)
            _count += 1
            defer { failNext = false }
            return (_count, failNext)
        }
        if delay > 0 { try? await Task.sleep(nanoseconds: delay) }
        lock.withLock { active -= 1 }
        if fail { throw CaptureError.windowNotFound }
        return CapturedFrame(image: tinyImage, windowFrame: .zero, scale: 1, pid: pid_t(n))
    }
}

private final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSinceReferenceDate: 0)
    var now: Date { lock.withLock { current } }
    func advance(_ seconds: TimeInterval) { lock.withLock { current += seconds } }
}

private let tinyImage: CGImage = {
    let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    return ctx.makeImage()!
}()

@Test func nearbyFrameRequestsReuseTheSameCapture() async throws {
    let capturer = FakeCapturer(), clock = FakeClock()
    let source = FrameSource(capturer: capturer, now: { clock.now })

    let first = try await source.frame(maxAge: 0.1)
    clock.advance(0.05)
    let second = try await source.frame(maxAge: 0.1)

    #expect(capturer.count == 1)
    #expect(first.pid == second.pid)
}

@Test func frameRequestAfterMaxAgeCapturesAgain() async throws {
    let capturer = FakeCapturer(), clock = FakeClock()
    let source = FrameSource(capturer: capturer, now: { clock.now })

    let first = try await source.frame(maxAge: 0.1)
    clock.advance(0.1)
    let second = try await source.frame(maxAge: 0.1)

    #expect(capturer.count == 2)
    #expect(first.pid != second.pid)
}

@Test func concurrentFrameRequestsNeverOverlapOnTheCapturer() async throws {
    let capturer = FakeCapturer(delayMilliseconds: 20)
    let source = FrameSource(capturer: capturer)

    // maxAge 0: every request wants a capture of its own, so they must queue up.
    try await withThrowingTaskGroup(of: CapturedFrame.self) { group in
        for _ in 0..<5 { group.addTask { try await source.frame(maxAge: 0) } }
        for try await _ in group {}
    }

    #expect(capturer.maxConcurrent == 1)
    #expect(capturer.count == 5)
}

@Test func requestsArrivingDuringACaptureShareIt() async throws {
    let capturer = FakeCapturer(delayMilliseconds: 20)
    let source = FrameSource(capturer: capturer)

    let pids = try await withThrowingTaskGroup(of: pid_t.self) { group in
        for _ in 0..<3 { group.addTask { try await source.frame(maxAge: 1).pid } }
        return try await group.reduce(into: Set<pid_t>()) { $0.insert($1) }
    }

    #expect(capturer.count == 1)
    #expect(pids == [1])
}

@Test func failedCaptureIsRetriedOnTheNextRequest() async throws {
    let capturer = FakeCapturer()
    let source = FrameSource(capturer: capturer)
    capturer.failNextCapture()

    await #expect(throws: CaptureError.self) { try await source.frame(maxAge: 1) }
    let frame = try await source.frame(maxAge: 1)

    #expect(frame.pid == 2)
}

@Test func everyLoopGetsFramesAsRecentAsTheFastestLoopNeeds() async throws {
    let capturer = FakeCapturer(), clock = FakeClock()
    let source = FrameSource(capturer: capturer, now: { clock.now })

    _ = try await source.frame(for: .healer, every: 0.1)
    _ = try await source.frame(for: .cavebot, every: 1)
    #expect(capturer.count == 1)
    // Half the Cavebot's interval would allow this frame, but the Healer reads every 0.1 s.
    clock.advance(0.06)
    _ = try await source.frame(for: .cavebot, every: 1)

    #expect(capturer.count == 2)
}

@Test func aStoppedLoopNoLongerMakesFramesFresher() async throws {
    let capturer = FakeCapturer(), clock = FakeClock()
    let source = FrameSource(capturer: capturer, now: { clock.now })

    _ = try await source.frame(for: .healer, every: 0.1)
    await source.stopReading(.healer)
    clock.advance(0.06)
    _ = try await source.frame(for: .cavebot, every: 1)

    #expect(capturer.count == 1)
}
