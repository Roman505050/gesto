import Foundation
import Testing

@testable import Gesto

struct AudioActivityTests {
    private let ownPID: pid_t = 100

    private func process(
        _ bundleID: String, pid: pid_t = 200, playing: Bool = false, recording: Bool = false
    ) -> AudioProcess {
        AudioProcess(bundleID: bundleID, pid: pid, isPlaying: playing, isRecording: recording)
    }

    private func activity(
        _ processes: [AudioProcess], source: SoundSource = .any, selected: [String] = []
    ) -> AudioActivity {
        AudioActivity(processes: processes, source: source, selectedApps: selected, ownPID: ownPID)
    }

    @Test func anySoundCounts() {
        #expect(activity([process("com.google.Chrome", playing: true)]).isSoundPlaying)
        #expect(!activity([process("com.google.Chrome")]).isSoundPlaying)
        #expect(!activity([]).isSoundPlaying)
    }

    @Test func ownProcessIsIgnored() {
        let own = activity([process("local.gesto", pid: ownPID, playing: true, recording: true)])

        #expect(!own.isSoundPlaying)
        #expect(!own.isMicrophoneBusy)
    }

    @Test func selectedAppsOnly() {
        let selected = ["com.spotify.client"]

        #expect(
            activity([process("com.spotify.client", playing: true)], source: .selectedApps, selected: selected)
                .isSoundPlaying)
        #expect(
            !activity([process("com.google.Chrome", playing: true)], source: .selectedApps, selected: selected)
                .isSoundPlaying)
    }

    @Test func helperOfASelectedAppCounts() {
        let selected = ["com.google.Chrome"]

        #expect(
            activity([process("com.google.Chrome.helper", playing: true)], source: .selectedApps, selected: selected)
                .isSoundPlaying)
        #expect(
            !activity([process("com.google.ChromeCanary", playing: true)], source: .selectedApps, selected: selected)
                .isSoundPlaying)
    }

    @Test(arguments: [SoundSource.any, .selectedApps])
    func microphoneIsSeenInBothModes(source: SoundSource) {
        let call = activity(
            [process("us.zoom.xos", recording: true)], source: source, selected: ["com.spotify.client"])

        #expect(call.isMicrophoneBusy)
        #expect(!call.isSoundPlaying)
    }

    @Test(arguments: ["com.apple.CoreSpeech", "com.apple.corespeechd"])
    func voiceTriggerIsNotACall(bundleID: String) {
        #expect(!activity([process(bundleID, recording: true)]).isMicrophoneBusy)
    }

    @Test(arguments: ["com.apple.audio.SystemSoundServer-OSX", "systemsoundserverd"])
    func systemSoundsDoNotCount(bundleID: String) {
        #expect(!activity([process(bundleID, playing: true)]).isSoundPlaying)
    }
}
