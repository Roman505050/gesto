import CoreMedia
import Vision

/// Finds the hands in camera frames. Used from one queue at a time.
final class HandTracker {
    private static let minConfidence: VNConfidence = 0.3
    /// Lower for the tip of the index finger: in a fast turn it is read well, yet with little confidence.
    private static let minTipConfidence: VNConfidence = 0.1

    private let request: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 2
        return request
    }()

    /// A frame that cannot be read counts as one without hands.
    func frame(from buffer: CMSampleBuffer) -> HandFrame {
        HandFrame(time: CMSampleBufferGetPresentationTimeStamp(buffer).seconds, hands: hands(in: buffer))
    }

    /// Turns a point of the image, whose origin is at the bottom left, into one as the user sees it.
    static func userPoint(_ vision: CGPoint, aspect: CGFloat) -> CGPoint {
        CGPoint(x: (1 - vision.x) * aspect, y: 1 - vision.y)
    }

    private func hands(in buffer: CMSampleBuffer) -> [HandPose] {
        guard let image = CMSampleBufferGetImageBuffer(buffer),
            (try? VNImageRequestHandler(cvPixelBuffer: image).perform([request])) != nil
        else { return [] }

        let aspect = CGFloat(CVPixelBufferGetWidth(image)) / CGFloat(CVPixelBufferGetHeight(image))
        return (request.results ?? []).map { pose(of: $0, aspect: aspect) }
    }

    private func pose(of hand: VNHumanHandPoseObservation, aspect: CGFloat) -> HandPose {
        var pose = HandPose(points: [:])
        for joint in HandJoint.allCases {
            let minConfidence = joint == .indexTip ? Self.minTipConfidence : Self.minConfidence
            guard let point = try? hand.recognizedPoint(joint.visionName), point.confidence >= minConfidence
            else { continue }
            pose.points[joint] = Self.userPoint(point.location, aspect: aspect)
        }
        return pose
    }
}

extension HandJoint {
    fileprivate var visionName: VNHumanHandPoseObservation.JointName {
        switch self {
        case .wrist: .wrist
        case .thumbTip: .thumbTip
        case .indexMCP: .indexMCP
        case .indexPIP: .indexPIP
        case .indexTip: .indexTip
        case .middleMCP: .middleMCP
        case .middlePIP: .middlePIP
        case .middleTip: .middleTip
        case .ringPIP: .ringPIP
        case .ringTip: .ringTip
        case .littlePIP: .littlePIP
        case .littleTip: .littleTip
        }
    }
}
