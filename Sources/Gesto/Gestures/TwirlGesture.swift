import Foundation

/// An index finger circling around its knuckle, whichever way it points.
///
/// A real turn is fast, about three a second, and blurs the hand: a pose held from frame to frame cannot be relied on.
/// What stays readable is the direction from the knuckle to the fingertip. Nearly a whole circle one way starts the
/// gesture, which waving, pointing or a hand at the face do not make.
final class TwirlGesture: Gesture {
    /// Degrees one way that start the gesture, and the time they may take.
    private static let startTurn = 300.0
    private static let startWindow: TimeInterval = 2
    /// How much of all the movement in that time has to go the same way.
    private static let startSteadiness = 0.8
    /// A turn is reported in pieces of at least this many degrees, so that a trembling point adds nothing.
    private static let reportTurn = 45.0
    /// The gesture ends after this long without such a piece.
    private static let restDuration: TimeInterval = 0.5
    private static let lostDuration: TimeInterval = 0.4
    /// A direction older than this says nothing about the way the finger went since.
    private static let directionLife: TimeInterval = 0.2
    /// The knuckle moves along with the finger, so its place is averaged over about this long.
    private static let knuckleSmoothing: TimeInterval = 0.5

    // In units of the frame's height.
    /// A fingertip closer to the knuckle has no clear direction. That also leaves out hands far away.
    private static let minReach: CGFloat = 0.05
    /// A hand farther than this from where one was is another hand.
    private static let sameHandDistance: CGFloat = 0.4

    /// One hand followed from frame to frame.
    private struct Track {
        var knuckle: CGPoint
        var lastSeen: TimeInterval
        var direction: (degrees: Double, time: TimeInterval)?
        /// The turns of the last seconds, while the gesture has not started.
        var trail: [(time: TimeInterval, degrees: Double)] = []
        var isTwirling = false
        /// Turned, but not reported yet.
        var pending = 0.0
        var lastReport: TimeInterval = 0
    }

    let id = "twirl"
    var isActive: Bool { tracks.contains(where: \.isTwirling) }

    /// Degrees turned, positive for clockwise as the user sees it.
    private let onTurn: (Double) -> Void
    private var tracks: [Track] = []

    init(onTurn: @escaping (_ degrees: Double) -> Void) {
        self.onTurn = onTurn
    }

    func process(_ frame: HandFrame) {
        tracks.removeAll { frame.time - $0.lastSeen >= Self.lostDuration }

        var turned = 0.0
        var free = Array(tracks.indices)
        for hand in frame.hands {
            // In a fast turn the knuckle is missing from many frames; the tip is never far from it.
            let knuckle = hand.points[.indexMCP]
            let tip = hand.points[.indexTip]
            guard let place = knuckle ?? tip else { continue }

            let nearest = free.min { tracks[$0].knuckle.distance(to: place) < tracks[$1].knuckle.distance(to: place) }
            if let index = nearest, tracks[index].knuckle.distance(to: place) <= Self.sameHandDistance {
                free.removeAll { $0 == index }
                turned += follow(&tracks[index], knuckle: knuckle, tip: tip, at: frame.time)
            } else if let knuckle {
                tracks.append(Track(knuckle: knuckle, lastSeen: frame.time))
            }
        }

        if turned != 0 {
            onTurn(turned)
        }
    }

    func reset() {
        tracks = []
    }

    /// Returns the degrees to report.
    private func follow(_ track: inout Track, knuckle: CGPoint?, tip: CGPoint?, at time: TimeInterval) -> Double {
        if let knuckle {
            let weight = 1 - exp(-(time - track.lastSeen) / Self.knuckleSmoothing)
            track.knuckle.x += weight * (knuckle.x - track.knuckle.x)
            track.knuckle.y += weight * (knuckle.y - track.knuckle.y)
        }
        track.lastSeen = time

        let step = tip.map { turn(of: &track, to: $0, at: time) } ?? 0
        return track.isTwirling
            ? goOn(&track, turned: step, at: time)
            : start(&track, turned: step, at: time)
    }

    /// Degrees since the last clear direction; with y down clockwise is positive.
    ///
    /// The finger is hidden on a part of the circle, so a step may be large. A misread point goes there and back again,
    /// which adds up to nothing.
    private func turn(of track: inout Track, to tip: CGPoint, at time: TimeInterval) -> Double {
        guard tip.distance(to: track.knuckle) >= Self.minReach else { return 0 }
        let degrees = atan2(tip.y - track.knuckle.y, tip.x - track.knuckle.x) * 180 / .pi
        defer { track.direction = (degrees, time) }

        guard let last = track.direction, time - last.time <= Self.directionLife else { return 0 }
        return remainder(degrees - last.degrees, 360)
    }

    private func start(_ track: inout Track, turned step: Double, at time: TimeInterval) -> Double {
        track.trail.removeAll { time - $0.time > Self.startWindow }
        track.trail.append((time, step))

        // From now back, so that what the hand did before the circle does not count against it.
        var net = 0.0
        var total = 0.0
        for (_, degrees) in track.trail.reversed() {
            net += degrees
            total += abs(degrees)
            if abs(net) >= Self.startTurn, abs(net) >= Self.startSteadiness * total {
                track.isTwirling = true
                track.trail = []
                track.pending = 0
                track.lastReport = time
                break
            }
        }
        return 0
    }

    private func goOn(_ track: inout Track, turned step: Double, at time: TimeInterval) -> Double {
        track.pending += step
        if abs(track.pending) >= Self.reportTurn {
            defer { track.pending = 0 }
            track.lastReport = time
            return track.pending
        }
        if time - track.lastReport >= Self.restDuration {
            track.isTwirling = false
        }
        return 0
    }
}
