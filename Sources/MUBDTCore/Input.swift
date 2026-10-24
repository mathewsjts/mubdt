import AppKit
import ApplicationServices
import CoreGraphics

public enum MouseButton: String, Codable, CaseIterable, Sendable {
    case left, right

    public var label: String { self == .left ? "Esquerdo" : "Direito" }
}

/// Synthesizes mouse and keyboard events. Requires the Accessibility permission.
public enum Input {
    public static var hasAccessibilityPermission: Bool { AXIsProcessTrusted() }

    @discardableResult
    public static func requestAccessibilityPermission() -> Bool {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    /// Brings the app to the front so clicks land on it instead of on windows covering it.
    public static func activate(pid: pid_t) {
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isActive else { return }
        app.activate()
        usleep(120_000)
    }

    /// - Parameter condition: checked right before the click goes out, after any click or key of
    ///   another module ahead of it; false skips the click.
    /// - Returns: false when `condition` failed.
    @discardableResult
    public static func click(at point: CGPoint, button: MouseButton = .left, restoreCursor: Bool = true, if condition: () -> Bool = { true }) -> Bool {
        sequencer.run(clickSteps(at: point, button: button, restoreCursor: restoreCursor), if: condition)
    }

    /// Presses a hotkey such as "F5", "r", "ctrl+r" or "shift+F1".
    /// - Parameter condition: checked right before the key goes out, after any click or key of
    ///   another module ahead of it; false skips the press.
    /// - Returns: false when the hotkey is invalid or `condition` failed.
    public static func press(_ hotkey: String, if condition: () -> Bool = { true }) -> Bool {
        guard let (code, flags) = parseHotkey(hotkey) else { return false }
        return sequencer.run(keySteps(code: code, flags: flags), if: condition)
    }

    /// Shared by every module, so a key from one never lands in the middle of another's click.
    public static let sequencer = InputSequencer(perform: SystemInputPerformer().perform)

    /// Move, press, release and (optionally) put the cursor back where it was.
    public static func clickSteps(at point: CGPoint, button: MouseButton, restoreCursor: Bool) -> [InputStep] {
        var steps: [InputStep] = restoreCursor ? [.saveCursor] : []
        steps += [
            .mouse(.move, button, point), .pause(25_000),
            .mouse(.down, button, point), .pause(40_000),
            .mouse(.up, button, point),
        ]
        if restoreCursor { steps += [.pause(25_000), .restoreCursor] }
        return steps
    }

    public static func keySteps(code: CGKeyCode, flags: CGEventFlags) -> [InputStep] {
        [.key(code, flags, down: true), .pause(40_000), .key(code, flags, down: false)]
    }

    public static func parseHotkey(_ text: String) -> (CGKeyCode, CGEventFlags)? {
        var flags: CGEventFlags = []
        var key: String?
        for part in text.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch part {
            case "ctrl", "control": flags.insert(.maskControl)
            case "shift": flags.insert(.maskShift)
            case "alt", "opt", "option": flags.insert(.maskAlternate)
            case "cmd", "command": flags.insert(.maskCommand)
            default: key = part
            }
        }
        guard let key, let code = keyCodes[key] else { return nil }
        return (code, flags)
    }

    private static let keyCodes: [String: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12,
        "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23,
        "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34,
        "p": 35, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46,
        ".": 47, "space": 49, "esc": 53, "return": 36, "enter": 36, "tab": 48,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
        "f9": 101, "f10": 109, "f11": 103, "f12": 111,
    ]
}

public enum MouseAction: Sendable { case move, down, up }

/// One step of an input sequence (a whole click or a whole key press).
public enum InputStep: Equatable, @unchecked Sendable {
    case mouse(MouseAction, MouseButton, CGPoint)
    case key(CGKeyCode, CGEventFlags, down: Bool)
    case pause(useconds_t)
    /// Remembers where the cursor is, for `restoreCursor` at the end of the same sequence.
    case saveCursor
    case restoreCursor
}

/// Runs input sequences one at a time: a sequence never interleaves with another one,
/// whichever thread or module sent it.
public final class InputSequencer: @unchecked Sendable {
    private let lock = NSLock()
    private let perform: (InputStep) -> Void

    public init(perform: @escaping (InputStep) -> Void) {
        self.perform = perform
    }

    /// - Parameter condition: checked once this sequence's turn comes, right before its first
    ///   step (e.g. "Tibia is still in front" after waiting for another module's click).
    /// - Returns: false when `condition` failed and nothing was sent.
    @discardableResult
    public func run(_ steps: [InputStep], if condition: () -> Bool = { true }) -> Bool {
        lock.withLock {
            guard condition() else { return false }
            steps.forEach(perform)
            return true
        }
    }
}

/// Posts the steps as real CGEvents. Only used through an `InputSequencer`, which serializes access.
final class SystemInputPerformer: @unchecked Sendable {
    private var savedCursor: CGPoint?

    func perform(_ step: InputStep) {
        let source = CGEventSource(stateID: .hidSystemState)
        switch step {
        case let .mouse(action, button, point):
            let cgButton: CGMouseButton = button == .left ? .left : .right
            let type: CGEventType = switch (action, button) {
            case (.move, _): .mouseMoved
            case (.down, .left): .leftMouseDown
            case (.up, .left): .leftMouseUp
            case (.down, .right): .rightMouseDown
            case (.up, .right): .rightMouseUp
            }
            CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: cgButton)?.post(tap: .cghidEventTap)
        case let .key(code, flags, down):
            let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        case let .pause(microseconds):
            usleep(microseconds)
        case .saveCursor:
            savedCursor = CGEvent(source: nil)?.location
        case .restoreCursor:
            guard let savedCursor else { return }
            CGWarpMouseCursorPosition(savedCursor)
            CGAssociateMouseAndMouseCursorPosition(1)
            // A warp sends no event: without this move Tibia still draws the mouse over what was
            // clicked (a pink frame and a tooltip on a Battle List entry).
            CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: savedCursor, mouseButton: .left)?.post(tap: .cghidEventTap)
            self.savedCursor = nil
        }
    }
}
