import Foundation

/// Something that grabs a frame of the Tibia window (`TibiaCapturer`, or a fake in tests).
public protocol FrameCapturing: Sendable {
    func capture() async throws -> CapturedFrame
}

extension TibiaCapturer: FrameCapturing {}

/// Capture source shared by the modules that read the screen (Cavebot, Healer, Calibração).
/// A request gets the last frame when it is recent enough, otherwise it triggers a new capture.
/// Only one capture runs at a time (`TibiaCapturer` keeps mutable state); requests arriving
/// meanwhile wait for it and reuse its frame when that is recent enough for them.
public actor FrameSource {
    private let capturer: FrameCapturing
    private let now: @Sendable () -> Date
    private var last: (frame: CapturedFrame, at: Date)?
    private var inFlight: Task<CapturedFrame, Error>?

    public init(capturer: FrameCapturing = TibiaCapturer(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.capturer = capturer
        self.now = now
    }

    /// A frame captured less than `maxAge` seconds ago. `maxAge: 0` always captures a new one.
    public func frame(maxAge: TimeInterval) async throws -> CapturedFrame {
        while true {
            if let last, now().timeIntervalSince(last.at) < maxAge { return last.frame }
            if let inFlight {
                _ = try await inFlight.value
                continue
            }
            let task = Task { try await captureAndStore() }
            inFlight = task
            return try await task.value
        }
    }

    private func captureAndStore() async throws -> CapturedFrame {
        defer { inFlight = nil }
        let frame = try await capturer.capture()
        last = (frame, now())
        return frame
    }
}
