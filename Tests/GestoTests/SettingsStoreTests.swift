import Carbon.HIToolbox
import Foundation
import Testing

@testable import Gesto

@MainActor
struct SettingsStoreTests {
    @Test func defaultsMatchTheSpec() throws {
        try withDefaults { defaults in
            let store = SettingsStore(defaults: defaults)

            #expect(store.isEnabled)
            #expect(store.twirlEnabled)
            #expect(store.percentPerTurn == 10)
            #expect(store.soundSource == .any)
            #expect(store.selectedApps == ["com.apple.Music", "com.spotify.client"])
            #expect(store.pauseOnCalls)
            #expect(store.quietDelay == 10)
            #expect(store.hotkey == .standard)
            #expect(HotkeyCombo.standard == HotkeyCombo(keyCode: 5, modifiers: UInt32(controlKey | optionKey), label: "G"))
            #expect(SettingsStore.turnRange == 5...50)
            #expect(SettingsStore.quietDelays == [5, 10, 30])
        }
    }

    @Test func everyValueSurvivesANewStore() throws {
        try withDefaults { defaults in
            let combo = HotkeyCombo(keyCode: 46, modifiers: UInt32(cmdKey | shiftKey), label: "M")
            let first = SettingsStore(defaults: defaults)
            first.isEnabled = false
            first.twirlEnabled = false
            first.percentPerTurn = 45
            first.soundSource = .selectedApps
            first.selectedApps = ["org.videolan.vlc"]
            first.pauseOnCalls = false
            first.quietDelay = 30
            first.hotkey = combo

            let second = SettingsStore(defaults: defaults)

            #expect(!second.isEnabled)
            #expect(!second.twirlEnabled)
            #expect(second.percentPerTurn == 45)
            #expect(second.soundSource == .selectedApps)
            #expect(second.selectedApps == ["org.videolan.vlc"])
            #expect(!second.pauseOnCalls)
            #expect(second.quietDelay == 30)
            #expect(second.hotkey == combo)
        }
    }

    @Test(arguments: [(500, 50), (1, 5)])
    func valuesOutOfRangeAreClamped(stored: Int, expected: Int) throws {
        try withDefaults { defaults in
            defaults.set(stored, forKey: "percentPerTurn")
            defaults.set(7, forKey: "quietDelay")

            let store = SettingsStore(defaults: defaults)

            #expect(store.percentPerTurn == expected)
            #expect(store.quietDelay == 10)
        }
    }

    @Test func damagedHotkeyFallsBackToStandard() throws {
        try withDefaults { defaults in
            defaults.set(Data("not a hotkey".utf8), forKey: "hotkey")

            #expect(SettingsStore(defaults: defaults).hotkey == .standard)
        }
    }

    @Test func displayOrdersModifiers() {
        let all = UInt32(cmdKey | shiftKey | optionKey | controlKey)

        #expect(HotkeyCombo(keyCode: 46, modifiers: all, label: "M").display == "⌃⌥⇧⌘M")
        #expect(HotkeyCombo.standard.display == "⌃⌥G")
    }
}
