import Carbon.HIToolbox

/// System-wide hotkey. Unlike an NSEvent monitor it needs no Accessibility permission, works
/// whichever app is focused, and swallows the keystroke so Tibia doesn't receive it.
final class GlobalHotKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    /// - Parameters:
    ///   - keyCode: virtual key code, e.g. `kVK_ANSI_P`.
    ///   - modifiers: Carbon modifier mask, e.g. `controlKey | optionKey`.
    init?(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return noErr }
            Unmanaged<GlobalHotKey>.fromOpaque(context).takeUnretainedValue().action()
            return noErr
        }, 1, &spec, context, &handler)
        guard installed == noErr else { return nil }

        let id = EventHotKeyID(signature: OSType(0x4D55_4244), id: 1) // "MUBD"
        guard RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &hotKey) == noErr else {
            return nil
        }
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }
}
