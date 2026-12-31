import AppKit
import Carbon.HIToolbox
import Observation

/// Takes the next combination pressed in the settings window as the new hotkey.
@MainActor
@Observable
final class HotkeyRecorder {
    private(set) var isRecording = false
    /// Why the last combination was refused.
    private(set) var refusal: String?

    @ObservationIgnored private let state: AppState
    @ObservationIgnored private var monitor: Any?

    init(state: AppState) {
        self.state = state
    }

    func start() {
        guard monitor == nil else { return }
        // Otherwise the current combination would toggle the gestures instead of being recorded.
        state.suspendHotkey()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            self.record(event)
            return nil
        }
        isRecording = true
    }

    func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        isRecording = false
        refusal = nil
        state.resumeHotkey()
    }

    private func record(_ event: NSEvent) {
        guard event.keyCode != kVK_Escape else { return stop() }
        guard let combo = HotkeyCombo(event: event) else { return }

        if !Hotkey.isUsable(combo) {
            refusal = "Додай ⌃, ⌥ або ⌘."
        } else if !state.setHotkey(combo) {
            refusal = "Ця комбінація вже зайнята."
        } else {
            stop()
        }
    }
}

extension HotkeyCombo {
    private static let flags: [(carbon: Int, cocoa: NSEvent.ModifierFlags)] = [
        (controlKey, .control), (optionKey, .option), (shiftKey, .shift), (cmdKey, .command),
    ]

    /// Keys that type nothing visible: how to show them, and the character a menu knows them by.
    private static let namedKeys: [Int: (label: String, character: Int)] = {
        var keys: [Int: (label: String, character: Int)] = [
            kVK_Space: ("Пробіл", 0x20),
            kVK_Return: ("↩", NSCarriageReturnCharacter),
            kVK_Tab: ("⇥", NSTabCharacter),
            kVK_Delete: ("⌫", NSBackspaceCharacter),
            kVK_ForwardDelete: ("⌦", NSDeleteFunctionKey),
            kVK_LeftArrow: ("←", NSLeftArrowFunctionKey),
            kVK_RightArrow: ("→", NSRightArrowFunctionKey),
            kVK_UpArrow: ("↑", NSUpArrowFunctionKey),
            kVK_DownArrow: ("↓", NSDownArrowFunctionKey),
            kVK_Home: ("↖", NSHomeFunctionKey),
            kVK_End: ("↘", NSEndFunctionKey),
            kVK_PageUp: ("⇞", NSPageUpFunctionKey),
            kVK_PageDown: ("⇟", NSPageDownFunctionKey),
        ]
        let functionKeys = [
            kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
        ]
        for (index, keyCode) in functionKeys.enumerated() {
            keys[keyCode] = ("F\(index + 1)", NSF1FunctionKey + index)
        }
        return keys
    }()

    /// `nil` if the key has no name to show.
    init?(event: NSEvent) {
        guard let label = Self.namedKeys[Int(event.keyCode)]?.label ?? Self.latinLabel(of: event.keyCode) else {
            return nil
        }
        let modifiers = Self.flags.filter { event.modifierFlags.contains($0.cocoa) }.reduce(0) { $0 | $1.carbon }
        self.init(keyCode: UInt32(event.keyCode), modifiers: UInt32(modifiers), label: label)
    }

    /// The key as `NSMenuItem.keyEquivalent` wants it.
    var menuKey: String {
        guard let named = Self.namedKeys[Int(keyCode)], let scalar = Unicode.Scalar(named.character) else {
            return label.lowercased()
        }
        return String(Character(scalar))
    }

    var menuModifiers: NSEvent.ModifierFlags {
        Self.flags.filter { modifiers & UInt32($0.carbon) != 0 }.reduce(into: []) { $0.insert($1.cocoa) }
    }

    /// The letter on the key in the Latin layout, whichever layout is on: a combination belongs to the key.
    private static func latinLabel(of keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }

        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = layout.withUnsafeBytes {
            UCKeyTranslate(
                $0.bindMemory(to: UCKeyboardLayout.self).baseAddress, keyCode, UInt16(kUCKeyActionDisplay), 0,
                UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys,
                characters.count, &length, &characters)
        }
        guard status == noErr else { return nil }

        let label = String(utf16CodeUnits: characters, count: length).uppercased()
        let isVisible = label.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
        return label.isEmpty || !isVisible ? nil : label
    }
}
