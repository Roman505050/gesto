import AudioToolbox

/// The volume of the current output, set through CoreAudio. Needs no permission, and draws nothing: the sliders of
/// macOS follow by themselves.
struct SystemVolume {
    /// The fine step of the volume keys: this many make the whole range.
    static let stepsInFullRange = 64

    /// What was set last. The output may read back a rounded value.
    private var lastSet: (device: AudioObjectID, level: Float)?

    /// Positive steps are louder. `false` if the output has no volume of its own, as many HDMI monitors.
    mutating func change(by steps: Int) -> Bool {
        guard let device = Self.defaultOutput(), let current = Self.read(device, Self.volume, Float(0)) else {
            return false
        }

        let level = Self.level(after: steps, from: current, lastSet: lastSet?.device == device ? lastSet?.level : nil)
        guard Self.write(device, Self.volume, level) else { return false }
        lastSet = (device, level)

        // As with the volume keys, louder also ends the silence.
        if steps > 0, Self.read(device, Self.mute, UInt32(0)) == 1 {
            _ = Self.write(device, Self.mute, UInt32(0))
        }
        return true
    }

    /// Stays on the grid of the steps. The last set level counts instead of the current one while the two are so close
    /// that only rounding by the output parts them; otherwise an output with few levels would swallow single steps.
    static func level(after steps: Int, from current: Float, lastSet: Float?) -> Float {
        let full = Float(stepsInFullRange)
        let isRounding = lastSet.map { abs($0 - current) <= 2 / full } ?? false
        let start = isRounding ? lastSet ?? current : current
        let step = (start * full).rounded() + Float(steps)
        return min(max(step, 0), full) / full
    }

    // MARK: - CoreAudio

    private static let volume = address(
        kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
    private static let mute = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)

    private static func defaultOutput() -> AudioObjectID? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        let device = read(
            system, address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal),
            AudioObjectID(kAudioObjectUnknown))
        return device == kAudioObjectUnknown ? nil : device
    }

    private static func address(
        _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<Value: BitwiseCopyable>(
        _ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ initial: Value
    ) -> Value? {
        var address = address
        var value = initial
        var size = UInt32(MemoryLayout<Value>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func write<Value: BitwiseCopyable>(
        _ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ value: Value
    ) -> Bool {
        var address = address
        var value = value
        var isSettable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(object, &address, &isSettable) == noErr, isSettable.boolValue else {
            return false
        }
        return AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<Value>.size), &value) == noErr
    }
}
