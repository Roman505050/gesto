import Testing

@testable import Gesto

struct SystemVolumeTests {
    @Test func oneStepIsASixtyFourth() {
        #expect(SystemVolume.level(after: 1, from: 0.25, lastSet: nil) == 0.265625)
        #expect(SystemVolume.level(after: -2, from: 0.25, lastSet: nil) == 0.21875)
    }

    @Test func staysInsideTheRange() {
        #expect(SystemVolume.level(after: 5, from: 0.99, lastSet: nil) == 1)
        #expect(SystemVolume.level(after: -5, from: 0.01, lastSet: nil) == 0)
    }

    @Test func aLevelBetweenStepsGoesToTheNearestFirst() {
        #expect(SystemVolume.level(after: 1, from: 0.2503, lastSet: nil) == 0.265625)
    }

    /// Some outputs have only 16 levels and read back a rounded one. Single steps must still add up.
    @Test func aCoarseOutputDoesNotSwallowSteps() {
        func rounded(_ level: Float) -> Float { (level * 16).rounded() / 16 }

        var lastSet: Float?
        var device: Float = 0.25
        for _ in 0..<16 {
            let level = SystemVolume.level(after: 1, from: device, lastSet: lastSet)
            lastSet = level
            device = rounded(level)
        }

        #expect(device == 0.5)
    }

    @Test func aChangeFromOutsideWins() {
        #expect(SystemVolume.level(after: 1, from: 0.5, lastSet: 0.25) == 0.515625)
    }
}
