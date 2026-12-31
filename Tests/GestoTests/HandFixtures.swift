import Foundation

@testable import Gesto

/// A hand with the index finger of the given length pointing at `degrees`: 0 is to the right, 90 is down.
func hand(knuckle: CGPoint = CGPoint(x: 0.6, y: 0.5), pointing degrees: Double, length: CGFloat = 0.2) -> HandPose {
    let angle = degrees * .pi / 180
    return HandPose(points: [
        .indexMCP: knuckle,
        .indexTip: CGPoint(x: knuckle.x + length * cos(angle), y: knuckle.y + length * sin(angle)),
    ])
}

/// A finger circling from straight up. Negative turns are counter-clockwise.
func circle(
    turns: Double, secondsPerTurn: Double = 0.35, fps: Double = 30, from start: TimeInterval = 0, length: CGFloat = 0.2
) -> [HandFrame] {
    let frames = Int((abs(turns) * secondsPerTurn * fps).rounded())
    return (0...frames).map { index in
        let degrees = -90 + turns * 360 * Double(index) / Double(frames)
        return HandFrame(time: start + Double(index) / fps, hands: [hand(pointing: degrees, length: length)])
    }
}

/// Fast turns as a camera sees them: the hand moves along with the finger, the tip is hidden on a part of the circle,
/// and the knuckle is missing from every fourth frame.
func fastTurns(perSecond: Double, seconds: Double, from start: TimeInterval = 0, fps: Double = 30) -> [HandFrame] {
    (0..<Int(seconds * fps)).map { index in
        let time = Double(index) / fps
        let degrees = -90 + 360 * perSecond * time
        let wobble = (degrees - 60) * .pi / 180
        let knuckle = CGPoint(x: 0.65 + 0.05 * cos(wobble), y: 0.45 + 0.05 * sin(wobble))

        var pose = hand(knuckle: knuckle, pointing: degrees)
        if abs(remainder(degrees - 10, 360)) < 45 {
            pose.points[.indexTip] = nil
        }
        if index % 4 == 3 {
            pose.points[.indexMCP] = nil
        }
        return HandFrame(time: start + time, hands: pose.points.isEmpty ? [] : [pose])
    }
}
