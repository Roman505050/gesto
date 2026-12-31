import Foundation
import Testing

@testable import Gesto

struct TwirlGestureTests {
    private final class Recorder {
        var turns: [(time: TimeInterval, degrees: Double)] = []
        var now: TimeInterval = 0

        func turns(from start: TimeInterval = 0, to end: TimeInterval = .infinity) -> Double {
            turns.filter { $0.time >= start && $0.time < end }.map(\.degrees).reduce(0, +) / 360
        }
    }

    private let recorder = Recorder()
    private let gesture: TwirlGesture

    init() {
        let recorder = self.recorder
        gesture = TwirlGesture { recorder.turns.append((recorder.now, $0)) }
    }

    private func feed(_ frames: [HandFrame]) {
        for frame in frames {
            recorder.now = frame.time
            gesture.process(frame)
        }
    }

    /// A still or moving hand for two seconds, by the time since the start.
    private func frames(from start: TimeInterval = 0, _ hands: (TimeInterval) -> [HandPose]) -> [HandFrame] {
        (0..<60).map { HandFrame(time: start + Double($0) / 30, hands: hands(Double($0) / 30)) }
    }

    @Test func isCalledTwirl() {
        #expect(gesture.id == "twirl")
    }

    // MARK: - Fast turns

    @Test func fastTurnsCountBothWays() {
        feed(fastTurns(perSecond: 3, seconds: 4))
        feed(fastTurns(perSecond: -3.5, seconds: 2, from: 4))

        #expect((recorder.turns.first?.time ?? .infinity) < 0.6)
        #expect((10...12).contains(recorder.turns(to: 4)))
        #expect((-7.2 ... -5.8).contains(recorder.turns(from: 4)))
    }

    /// The camera sends 15 frames a second until it has seen a hand.
    @Test func fastTurnsStartAtTheSlowRate() {
        feed(fastTurns(perSecond: 2, seconds: 2, fps: 15))

        #expect((recorder.turns.first?.time ?? .infinity) < 0.9)
        #expect(recorder.turns() > 2)
    }

    /// Up, down, to the side and at rest, but never around.
    @Test func aFingerThatPointsAboutDoesNothing() {
        let stops: [Double] = [-90, 80, -90, -90, 10, -90, -170, -90]
        feed(
            (0..<240).map { index in
                let position = Double(index) / 30
                let stop = min(Int(position), stops.count - 2)
                let part = min(max((position - Double(stop)) * 2, 0), 1)
                let degrees = stops[stop] + (stops[stop + 1] - stops[stop]) * part
                return HandFrame(time: position, hands: [hand(pointing: degrees)])
            })

        #expect(!gesture.isActive)
        #expect(recorder.turns.isEmpty)
    }

    // MARK: - Start

    @Test func almostAWholeCircleStarts() {
        feed(circle(turns: 0.8))
        #expect(!gesture.isActive)

        gesture.reset()
        feed(circle(turns: 1, from: 10))
        #expect(gesture.isActive)
        #expect(recorder.turns.isEmpty)
    }

    @Test func aSlowCircleStartsToo() {
        feed(circle(turns: 1, secondsPerTurn: 1.8))
        #expect(gesture.isActive)
    }

    @Test func swingingBackAndForthDoesNotStart() {
        feed(frames { [hand(pointing: -90 + 150 * sin($0 * 12))] })
        #expect(!gesture.isActive)
        #expect(recorder.turns.isEmpty)
    }

    @Test func aHandThatOnlyMovesDoesNotStart() {
        feed(frames { [hand(knuckle: CGPoint(x: 0.2 + 0.4 * $0, y: 0.5), pointing: -90)] })
        #expect(!gesture.isActive)
    }

    @Test func aDistantHandDoesNotStart() {
        feed(circle(turns: 4, length: 0.04))
        #expect(!gesture.isActive)
    }

    /// The other hand rests in view, and comes first in the list.
    @Test func theOtherHandDoesNotGetInTheWay() {
        let resting = hand(knuckle: CGPoint(x: 1.1, y: 0.6), pointing: -90)
        feed(circle(turns: 4).map { HandFrame(time: $0.time, hands: [resting] + $0.hands) })

        #expect((2.7...3.3).contains(recorder.turns()))
    }

    // MARK: - Turning

    @Test(arguments: [15.0, 30.0]) func clockwiseIsPositive(fps: Double) {
        feed(circle(turns: 5, fps: fps))
        #expect((3.7...4.3).contains(recorder.turns()))
    }

    @Test func counterClockwiseIsNegative() {
        feed(circle(turns: -5))
        #expect((-4.3 ... -3.7).contains(recorder.turns()))
    }

    @Test func aTremblingFingerAddsNothing() {
        feed(circle(turns: 1))
        let before = recorder.turns.count
        feed(frames(from: 0.4) { [hand(pointing: -90 + 15 * sin($0 * 40))] })

        #expect(recorder.turns.count == before)
    }

    @Test func aMisreadPointAddsUpToNothing() {
        feed(circle(turns: 1))
        feed([
            HandFrame(time: 0.40, hands: [hand(pointing: 80)]), HandFrame(time: 0.43, hands: [hand(pointing: -90)]),
        ])
        #expect(abs(recorder.turns()) < 0.2)
    }

    // MARK: - End

    @Test func restingEndsTheGesture() {
        feed(circle(turns: 2))
        #expect(gesture.isActive)

        feed(frames(from: 0.75) { _ in [hand(pointing: -90)] })
        #expect(!gesture.isActive)
    }

    @Test func aLostHandEndsTheGesture() {
        feed(circle(turns: 2))
        feed([HandFrame(time: 1.0, hands: [])])
        #expect(gesture.isActive)

        feed([HandFrame(time: 1.2, hands: [])])
        #expect(!gesture.isActive)
    }

    @Test func aHandElsewhereStartsAnew() {
        feed(circle(turns: 2))
        let before = recorder.turns.count
        feed([HandFrame(time: 0.8, hands: [hand(knuckle: CGPoint(x: 1.2, y: 0.5), pointing: 0)])])

        #expect(recorder.turns.count == before)
    }

    @Test func resetForgetsEverything() {
        feed(circle(turns: 0.6))
        gesture.reset()
        feed(circle(turns: 0.6, from: 0.3))
        #expect(!gesture.isActive)

        feed(circle(turns: 2, from: 1))
        gesture.reset()
        #expect(!gesture.isActive)
    }
}
