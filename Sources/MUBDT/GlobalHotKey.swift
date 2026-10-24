import Carbon.HIToolbox
import os

/// System-wide hotkey. Unlike an NSEvent monitor it needs no Accessibility permission, works
/// whichever app is focused, and swallows the keystroke so Tibia doesn't receive it.
final class GlobalHotKey {
    /// Id of the next hotkey registered; behind a lock so it never depends on who creates them.
    private static let nextID = OSAllocatedUnfairLock(initialState: UInt32(1))

    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let id: EventHotKeyID
    private let action: () -> Void

    /// - Parameters:
    ///   - keyCode: virtual key code, e.g. `kVK_ANSI_P`.
    ///   - modifiers: Carbon modifier mask, e.g. `controlKey | optionKey`.
    init?(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        self.action = action
        let number = Self.nextID.withLock { next in
            defer { next += 1 }
            return next
        }
        id = EventHotKeyID(signature: OSType(0x4D55_4244), id: number) // "MUBD"
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        // Every hotkey's handler sees every hotkey press: each one acts only on its own id and
        // passes the others on, so ⌃⌥P and ⌃⌥H never trigger each other.
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var pressed = EventHotKeyID()
            let read = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                         nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            let me = Unmanaged<GlobalHotKey>.fromOpaque(context).takeUnretainedValue()
            guard read == noErr, pressed.signature == me.id.signature, pressed.id == me.id.id else {
                return OSStatus(eventNotHandledErr)
            }
            me.action()
            return noErr
        }, 1, &spec, context, &handler)
        guard installed == noErr else { return nil }

        guard RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &hotKey) == noErr else {
            return nil
        }
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }
}
