import Carbon.HIToolbox
import Foundation
import Observation

/// A global keyboard shortcut in the form Carbon registers it.
struct HotkeyCombo: Codable, Equatable {
    var keyCode: UInt32
    /// Carbon modifier flags.
    var modifiers: UInt32
    var label: String

    static let standard = HotkeyCombo(keyCode: UInt32(kVK_ANSI_G), modifiers: UInt32(controlKey | optionKey), label: "G")

    var display: String {
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return symbols.filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + label
    }
}

/// Which sound makes the app watch for gestures.
enum SoundSource: String, Codable {
    case any
    case selectedApps
}

/// The user's settings. Every change is written to `UserDefaults` at once.
@MainActor
@Observable
final class SettingsStore {
    static let turnRange = 5...50
    static let turnStep = 5
    static let quietDelays = [5, 10, 30]

    private enum Key {
        static let isEnabled = "isEnabled"
        static let twirlEnabled = "twirlEnabled"
        static let percentPerTurn = "percentPerTurn"
        static let soundSource = "soundSource"
        static let selectedApps = "selectedApps"
        static let pauseOnCalls = "pauseOnCalls"
        static let quietDelay = "quietDelay"
        static let hotkey = "hotkey"
    }

    var isEnabled: Bool { didSet { defaults.set(isEnabled, forKey: Key.isEnabled) } }
    var twirlEnabled: Bool { didSet { defaults.set(twirlEnabled, forKey: Key.twirlEnabled) } }
    var percentPerTurn: Int { didSet { defaults.set(percentPerTurn, forKey: Key.percentPerTurn) } }
    var soundSource: SoundSource { didSet { defaults.set(soundSource.rawValue, forKey: Key.soundSource) } }
    var selectedApps: [String] { didSet { defaults.set(selectedApps, forKey: Key.selectedApps) } }
    var pauseOnCalls: Bool { didSet { defaults.set(pauseOnCalls, forKey: Key.pauseOnCalls) } }
    /// Seconds of silence before the camera stops.
    var quietDelay: Int { didSet { defaults.set(quietDelay, forKey: Key.quietDelay) } }
    var hotkey: HotkeyCombo { didSet { defaults.set(try? JSONEncoder().encode(hotkey), forKey: Key.hotkey) } }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        isEnabled = defaults.object(forKey: Key.isEnabled) as? Bool ?? true
        twirlEnabled = defaults.object(forKey: Key.twirlEnabled) as? Bool ?? true

        let percent = defaults.object(forKey: Key.percentPerTurn) as? Int ?? 10
        percentPerTurn = min(max(percent, Self.turnRange.lowerBound), Self.turnRange.upperBound)

        soundSource = defaults.string(forKey: Key.soundSource).flatMap(SoundSource.init) ?? .any
        selectedApps = defaults.stringArray(forKey: Key.selectedApps) ?? ["com.apple.Music", "com.spotify.client"]
        pauseOnCalls = defaults.object(forKey: Key.pauseOnCalls) as? Bool ?? true

        let delay = defaults.object(forKey: Key.quietDelay) as? Int ?? 10
        quietDelay = Self.quietDelays.contains(delay) ? delay : 10

        hotkey = defaults.data(forKey: Key.hotkey)
            .flatMap { try? JSONDecoder().decode(HotkeyCombo.self, from: $0) } ?? .standard
    }
}
