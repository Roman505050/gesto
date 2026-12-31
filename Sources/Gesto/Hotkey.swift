import Carbon.HIToolbox

/// One keyboard shortcut that works in every app. Used on the main thread.
final class Hotkey {
    var onPress: (() -> Void)?

    private static let signature: OSType = 0x4753_544F  // "GSTO"

    private var handler: EventHandlerRef?
    private var registered: (combo: HotkeyCombo, reference: EventHotKeyRef)?
    private var lastID: UInt32 = 0

    deinit {
        unregister()
        if let handler {
            RemoveEventHandler(handler)
        }
    }

    /// `false` if the combination cannot be used or is taken; the one before it then stays.
    func register(_ combo: HotkeyCombo) -> Bool {
        guard Self.isUsable(combo), installHandler() else { return false }
        if let current = registered?.combo, current.keyCode == combo.keyCode, current.modifiers == combo.modifiers {
            // The system refuses to register the same keys twice.
            return true
        }

        lastID += 1
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            combo.keyCode, combo.modifiers, EventHotKeyID(signature: Self.signature, id: lastID),
            GetEventDispatcherTarget(),
            // Without this a combination taken by another app is accepted too.
            OptionBits(kEventHotKeyExclusive), &reference)
        guard status == noErr, let reference else { return false }

        unregister()
        registered = (combo, reference)
        return true
    }

    func unregister() {
        guard let registered else { return }
        UnregisterEventHotKey(registered.reference)
        self.registered = nil
    }

    /// Shift alone would take a letter away from typing.
    static func isUsable(_ combo: HotkeyCombo) -> Bool {
        combo.modifiers & UInt32(controlKey | optionKey | cmdKey) != 0
    }

    private func installHandler() -> Bool {
        guard handler == nil else { return true }

        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(
            GetEventDispatcherTarget(),
            { _, _, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                Unmanaged<Hotkey>.fromOpaque(context).takeUnretainedValue().onPress?()
                return noErr
            },
            1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
        return status == noErr
    }
}
