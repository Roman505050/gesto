import Foundation

/// What the app is doing right now.
enum Phase: Equatable {
    case off
    case waiting
    case watching
    /// The sound has stopped and the camera stays on for a while.
    case cooling(secondsLeft: Int)
    case gesturing

    var needsCamera: Bool {
        switch self {
        case .off, .waiting: false
        case .watching, .cooling, .gesturing: true
        }
    }
}

struct PhaseInput {
    var isEnabled: Bool
    var isAnyGestureOn: Bool
    var isSoundPlaying: Bool
    var isOnCall: Bool
    var isGestureActive: Bool
    /// Seconds of silence before the camera stops.
    var quietDelay: TimeInterval
}

/// Decides when the camera may watch. Time is always passed in.
struct PhaseMachine {
    /// Sound must play this long before the camera starts.
    static let soundDelay: TimeInterval = 1

    private(set) var phase = Phase.off
    private var soundSince: TimeInterval?
    private var quietSince: TimeInterval?

    mutating func update(_ input: PhaseInput, at now: TimeInterval) -> Phase {
        // With no gesture to look for, the camera would watch for nothing.
        if !input.isEnabled || !input.isAnyGestureOn {
            stop(in: .off)
        } else if input.isOnCall {
            stop(in: .waiting)
        } else if phase.needsCamera {
            keepWatching(input, at: now)
        } else {
            waitForSound(input, at: now)
        }
        return phase
    }

    private mutating func stop(in stopped: Phase) {
        phase = stopped
        soundSince = nil
        quietSince = nil
    }

    private mutating func waitForSound(_ input: PhaseInput, at now: TimeInterval) {
        guard input.isSoundPlaying else { return stop(in: .waiting) }

        let start = soundSince ?? now
        soundSince = start
        phase = now - start >= Self.soundDelay ? .watching : .waiting
    }

    private mutating func keepWatching(_ input: PhaseInput, at now: TimeInterval) {
        soundSince = nil
        if input.isSoundPlaying {
            quietSince = nil
            phase = input.isGestureActive ? .gesturing : .watching
            return
        }

        let start = quietSince ?? now
        quietSince = start
        let left = input.quietDelay - (now - start)
        guard left > 0 else { return stop(in: .waiting) }

        phase = input.isGestureActive ? .gesturing : .cooling(secondsLeft: Int(left.rounded(.up)))
    }
}
