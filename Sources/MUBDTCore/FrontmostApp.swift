import AppKit

/// The app in front, as `NSWorkspace` sees it on the main thread, readable from any thread
/// (the Healer checks it right before each key goes out, under the input lock).
public final class FrontmostApp: @unchecked Sendable {
    public static let shared = FrontmostApp()

    private let lock = NSLock()
    private var current: pid_t?
    private var observer: NSObjectProtocol?

    private init() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.set(app?.processIdentifier)
        }
        if Thread.isMainThread {
            set(NSWorkspace.shared.frontmostApplication?.processIdentifier)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.set(NSWorkspace.shared.frontmostApplication?.processIdentifier)
            }
        }
    }

    public var pid: pid_t? { lock.withLock { current } }

    private func set(_ pid: pid_t?) { lock.withLock { current = pid } }
}
