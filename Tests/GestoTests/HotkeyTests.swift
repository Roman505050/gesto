import Carbon.HIToolbox
import Testing

@testable import Gesto

struct HotkeyTests {
    @Test(arguments: [
        (0, false), (shiftKey, false),
        (optionKey, true), (controlKey, true), (cmdKey, true), (shiftKey | optionKey, true),
    ])
    func needsAModifier(modifiers: Int, isUsable: Bool) {
        let combo = HotkeyCombo(keyCode: UInt32(kVK_ANSI_G), modifiers: UInt32(modifiers), label: "G")

        #expect(Hotkey.isUsable(combo) == isUsable)
    }
}
