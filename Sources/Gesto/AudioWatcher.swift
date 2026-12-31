import CoreAudio
import Foundation

/// One process that CoreAudio knows about.
struct AudioProcess: Equatable {
    var bundleID: String
    var pid: pid_t
    var isPlaying: Bool
    var isRecording: Bool
}

/// What the processes mean for the app.
struct AudioActivity: Equatable {
    /// Short interface sounds, not something the user listens to.
    private static let systemSounds: Set = ["com.apple.audio.SystemSoundServer-OSX", "systemsoundserverd"]
    /// These listen for "Siri" all the time.
    private static let voiceTriggers: Set = ["com.apple.CoreSpeech", "com.apple.corespeechd"]

    var isSoundPlaying: Bool
    var isMicrophoneBusy: Bool

    init(processes: [AudioProcess], source: SoundSource, selectedApps: [String], ownPID: pid_t) {
        let others = processes.filter { $0.pid != ownPID }

        isSoundPlaying = others.contains { process in
            guard process.isPlaying, !Self.systemSounds.contains(process.bundleID) else { return false }
            switch source {
            case .any:
                return true
            case .selectedApps:
                // Browsers and others play through helpers such as `com.google.Chrome.helper`.
                return selectedApps.contains { process.bundleID == $0 || process.bundleID.hasPrefix($0 + ".") }
            }
        }
        isMicrophoneBusy = others.contains { $0.isRecording && !Self.voiceTriggers.contains($0.bundleID) }
    }
}

/// Reads the list of audio processes from CoreAudio. Needs no permission.
enum AudioWatcher {
    static func currentProcesses() -> [AudioProcess] {
        processObjects().compactMap(process)
    }

    private static func processObjects() -> [AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }

        let stride = MemoryLayout<AudioObjectID>.stride
        var objects = [AudioObjectID](repeating: kAudioObjectUnknown, count: Int(size) / stride)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &objects) == noErr else { return [] }

        // The list may have shrunk since its size was read.
        return Array(objects.prefix(Int(size) / stride))
    }

    /// `nil` if the process has vanished since the list was read.
    private static func process(_ object: AudioObjectID) -> AudioProcess? {
        guard
            let pid = read(object, kAudioProcessPropertyPID, pid_t(0)),
            let bundleID = read(object, kAudioProcessPropertyBundleID, nil as Unmanaged<CFString>?),
            let output = read(object, kAudioProcessPropertyIsRunningOutput, UInt32(0)),
            let input = read(object, kAudioProcessPropertyIsRunningInput, UInt32(0))
        else { return nil }

        return AudioProcess(
            // CoreAudio hands the string over to the caller, who releases it.
            bundleID: bundleID?.takeRetainedValue() as String? ?? "",
            pid: pid, isPlaying: output != 0, isRecording: input != 0)
    }

    private static func read<Value>(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: Value
    ) -> Value? {
        var address = address(selector)
        var value = initial
        var size = UInt32(MemoryLayout<Value>.size)
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        }
        return status == noErr ? value : nil
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
    }
}
