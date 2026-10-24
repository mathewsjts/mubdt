import AppKit
import CoreGraphics
import ScreenCaptureKit

public struct CapturedFrame: @unchecked Sendable {
    public var image: CGImage
    /// Window frame in global screen points (top-left origin, same space as CGEvent).
    public var windowFrame: CGRect
    /// Captured pixels per point.
    public var scale: CGFloat
    public var pid: pid_t

    public init(image: CGImage, windowFrame: CGRect, scale: CGFloat, pid: pid_t) {
        self.image = image
        self.windowFrame = windowFrame
        self.scale = scale
        self.pid = pid
    }

    /// Converts a pixel of `image` into a global screen point.
    public func screenPoint(forPixel p: CGPoint) -> CGPoint {
        CGPoint(x: windowFrame.minX + p.x / scale, y: windowFrame.minY + p.y / scale)
    }

    /// Converts a rect in window points into image pixels.
    public func pixelRect(forPoints r: CGRect) -> CGRect {
        CGRect(x: r.minX * scale, y: r.minY * scale, width: r.width * scale, height: r.height * scale)
    }
}

public enum CaptureError: LocalizedError {
    case windowNotFound
    case permissionDenied

    public var errorDescription: String? {
        switch self {
        case .windowNotFound: "Janela do Tibia não encontrada (o cliente está aberto e visível?)"
        case .permissionDenied: "Sem permissão de Gravação de Tela"
        }
    }
}

/// Captures the Tibia client window with ScreenCaptureKit, even when other windows cover it.
public final class TibiaCapturer: @unchecked Sendable {
    public static let clientBundleID = "com.tibia.client"

    private var window: SCWindow?
    private var filter: SCContentFilter?

    public init() {}

    public static var hasScreenRecordingPermission: Bool { CGPreflightScreenCaptureAccess() }

    @discardableResult
    public static func requestScreenRecordingPermission() -> Bool { CGRequestScreenCaptureAccess() }

    public func capture() async throws -> CapturedFrame {
        if window == nil || currentFrame() == nil {
            try await findWindow()
        }
        guard let window, let filter, let frame = currentFrame() else { throw CaptureError.windowNotFound }

        let scale = CGFloat(filter.pointPixelScale)
        let config = SCStreamConfiguration()
        config.width = Int(frame.width * scale)
        config.height = Int(frame.height * scale)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.captureResolution = .best

        do {
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            return CapturedFrame(image: image, windowFrame: frame, scale: scale, pid: window.owningApplication?.processID ?? 0)
        } catch {
            self.window = nil
            throw error
        }
    }

    private func findWindow() async throws {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        } catch {
            throw TibiaCapturer.hasScreenRecordingPermission ? error : CaptureError.permissionDenied
        }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let candidates = content.windows.filter { w in
            guard let app = w.owningApplication, app.processID != ownPID, w.windowLayer == 0 else { return false }
            return app.bundleIdentifier == Self.clientBundleID || app.applicationName == "Tibia"
        }
        guard let best = candidates.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else {
            throw CaptureError.windowNotFound
        }
        window = best
        filter = SCContentFilter(desktopIndependentWindow: best)
    }

    /// Live window bounds; the SCWindow snapshot goes stale when the window moves.
    private func currentFrame() -> CGRect? {
        guard let id = window?.windowID,
              let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]],
              let bounds = info.first?[kCGWindowBounds as String] as? [String: CGFloat]
        else { return nil }
        return CGRect(x: bounds["X"] ?? 0, y: bounds["Y"] ?? 0, width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0)
    }
}
