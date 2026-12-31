import Testing

@testable import Gesto

struct PhaseMachineTests {
    private func input(
        enabled: Bool = true, anyGestureOn: Bool = true, sound: Bool = false, call: Bool = false,
        gesture: Bool = false
    ) -> PhaseInput {
        PhaseInput(
            isEnabled: enabled, isAnyGestureOn: anyGestureOn, isSoundPlaying: sound, isOnCall: call,
            isGestureActive: gesture, quietDelay: 10)
    }

    /// A machine that is already watching, sound having played since time 0.
    private func watchingMachine() -> PhaseMachine {
        var machine = PhaseMachine()
        _ = machine.update(input(sound: true), at: 0)
        _ = machine.update(input(sound: true), at: 1)
        return machine
    }

    @Test func offWhenDisabled() {
        var machine = PhaseMachine()
        #expect(machine.update(input(enabled: false, sound: true), at: 0) == .off)
        #expect(machine.update(input(enabled: false, sound: true), at: 5) == .off)

        var gesturing = watchingMachine()
        #expect(gesturing.update(input(sound: true, gesture: true), at: 2) == .gesturing)
        #expect(gesturing.update(input(enabled: false, sound: true, gesture: true), at: 3) == .off)
        #expect(gesturing.phase == .off)
    }

    @Test func offAtOnceWithoutAnyGesture() {
        var machine = watchingMachine()
        #expect(machine.phase == .watching)
        #expect(machine.update(input(anyGestureOn: false, sound: true), at: 1) == .off)
        #expect(machine.update(input(anyGestureOn: false, sound: true), at: 5) == .off)
        #expect(machine.update(input(sound: true), at: 6) == .waiting)
        #expect(machine.update(input(sound: true), at: 7) == .watching)
    }

    @Test func waitsUntilSoundHasPlayedForOneSecond() {
        var machine = PhaseMachine()

        #expect(PhaseMachine.soundDelay == 1)
        #expect(machine.update(input(sound: true), at: 0) == .waiting)
        #expect(machine.update(input(sound: true), at: 0.9) == .waiting)
        #expect(machine.update(input(sound: true), at: 1.0) == .watching)
    }

    @Test func shortBlipDoesNotStartTheCamera() {
        var machine = PhaseMachine()

        #expect(machine.update(input(sound: true), at: 0) == .waiting)
        #expect(machine.update(input(), at: 0.5) == .waiting)
        #expect(machine.update(input(sound: true), at: 0.8) == .waiting)
        #expect(machine.update(input(sound: true), at: 1.7) == .waiting)
        #expect(machine.update(input(sound: true), at: 1.8) == .watching)
    }

    @Test func gapBetweenTracksKeepsTheCamera() {
        var machine = watchingMachine()

        #expect(machine.update(input(), at: 20) == .cooling(secondsLeft: 10))
        #expect(machine.update(input(), at: 24.5) == .cooling(secondsLeft: 6))
        #expect(machine.update(input(sound: true), at: 25) == .watching)
    }

    @Test func soundThatReturnsResetsTheQuietClock() {
        var machine = watchingMachine()

        #expect(machine.update(input(), at: 20) == .cooling(secondsLeft: 10))
        #expect(machine.update(input(sound: true), at: 25) == .watching)
        #expect(machine.update(input(), at: 40) == .cooling(secondsLeft: 10))
    }

    @Test func silenceStopsTheCamera() {
        var machine = watchingMachine()

        #expect(machine.update(input(), at: 20) == .cooling(secondsLeft: 10))
        #expect(machine.update(input(), at: 30) == .waiting)
    }

    @Test func gestureShows() {
        var machine = watchingMachine()
        #expect(machine.update(input(sound: true, gesture: true), at: 2) == .gesturing)
        #expect(machine.update(input(sound: true), at: 3) == .watching)

        #expect(machine.update(input(), at: 20) == .cooling(secondsLeft: 10))
        #expect(machine.update(input(gesture: true), at: 25) == .gesturing)
        #expect(machine.update(input(), at: 26) == .cooling(secondsLeft: 4))
        #expect(machine.update(input(gesture: true), at: 29) == .gesturing)
        #expect(machine.update(input(gesture: true), at: 30) == .waiting)
    }

    @Test func callPausesAtOnce() {
        var machine = watchingMachine()

        #expect(machine.update(input(sound: true, call: true), at: 2) == .waiting)
        #expect(machine.update(input(sound: true, call: true), at: 10) == .waiting)
        #expect(machine.update(input(sound: true), at: 11) == .waiting)
        #expect(machine.update(input(sound: true), at: 11.9) == .waiting)
        #expect(machine.update(input(sound: true), at: 12) == .watching)
    }

    @Test func aCallDuringTheWaitStartsItAgain() {
        var machine = PhaseMachine()

        #expect(machine.update(input(sound: true), at: 0) == .waiting)
        #expect(machine.update(input(sound: true, call: true), at: 0.5) == .waiting)
        #expect(machine.update(input(sound: true), at: 1) == .waiting)
        #expect(machine.update(input(sound: true), at: 1.9) == .waiting)
        #expect(machine.update(input(sound: true), at: 2) == .watching)
    }

    @Test func needsCameraOnlyInTheLastThree() {
        #expect(!Phase.off.needsCamera)
        #expect(!Phase.waiting.needsCamera)
        #expect(Phase.watching.needsCamera)
        #expect(Phase.cooling(secondsLeft: 3).needsCamera)
        #expect(Phase.gesturing.needsCamera)
    }
}
