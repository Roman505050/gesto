import Foundation
import Testing

@testable import Gesto

struct HandTrackerTests {
    @Test func mirrorsAndFlips() {
        let point = HandTracker.userPoint(CGPoint(x: 0.25, y: 0.75), aspect: 4.0 / 3)

        #expect(abs(point.x - 1) < 1e-9)
        #expect(abs(point.y - 0.25) < 1e-9)
    }

    @Test func userClockwiseStaysClockwise() {
        // The camera faces the user, so their clockwise circle runs counter-clockwise in its image.
        let points = (0..<12).map { index in
            let angle = Double(index) / 12 * 2 * .pi
            return HandTracker.userPoint(
                CGPoint(x: 0.5 + 0.2 * cos(angle), y: 0.5 + 0.2 * sin(angle)), aspect: 4.0 / 3)
        }

        for index in points.indices {
            let (a, b, c) = (points[index], points[(index + 1) % 12], points[(index + 2) % 12])
            let cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
            // With y down a positive cross product is a clockwise bend.
            #expect(cross > 0)
        }
    }
}
