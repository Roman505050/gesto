import Foundation

enum HandJoint: CaseIterable {
    case wrist, thumbTip
    case indexMCP, indexPIP, indexTip
    case middleMCP, middlePIP, middleTip
    case ringPIP, ringTip
    case littlePIP, littleTip
}

/// One hand as the user sees it: x to the user's right, y down, both in units of the frame's height.
struct HandPose {
    var points: [HandJoint: CGPoint]
}

/// The hands seen in one camera frame.
struct HandFrame {
    var time: TimeInterval
    var hands: [HandPose]
}

extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        hypot(x - other.x, y - other.y)
    }
}
