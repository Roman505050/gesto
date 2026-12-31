import CoreMedia
import Testing

@testable import Gesto

struct CameraIntentTests {
    @Test func stopMakesTheTicketStale() {
        var intent = CameraIntent()
        let ticket = intent.start()
        #expect(intent.isCurrent(ticket))

        intent.stop()

        #expect(!intent.isCurrent(ticket))
    }

    @Test func secondStartReplacesTheFirst() {
        var intent = CameraIntent()
        let first = intent.start()
        let second = intent.start()
        #expect(!intent.isCurrent(first))
        #expect(intent.isCurrent(second))

        intent.stop()
        let third = intent.start()

        #expect(!intent.isCurrent(first))
        #expect(!intent.isCurrent(second))
        #expect(intent.isCurrent(third))
    }
}

struct FrameWatchTests {
    @Test func noFrameForTwoSecondsIsAStall() {
        let watch = FrameWatch()

        #expect(FrameWatch.patience == 2)
        #expect(!watch.isStalled(runningSince: 10, at: 10))
        #expect(!watch.isStalled(runningSince: 10, at: 11.9))
        #expect(watch.isStalled(runningSince: 10, at: 12))
    }

    @Test func everyFrameStartsTheWaitAgain() {
        var watch = FrameWatch()
        watch.frameArrived(at: 11)
        watch.frameHandled(at: 11.1)

        #expect(!watch.isStalled(runningSince: 10, at: 13))
        #expect(watch.isStalled(runningSince: 10, at: 13.2))
    }

    @Test func aSlowFirstFrameIsNotAStall() {
        var watch = FrameWatch()
        // It came before the status did.
        watch.frameArrived(at: 9.9)
        #expect(!watch.isStalled(runningSince: 10, at: 13.9))

        watch.frameHandled(at: 13.9)
        #expect(!watch.isStalled(runningSince: 10, at: 14))
        #expect(watch.isStalled(runningSince: 10, at: 16))
    }

    @Test func framesOfAnEarlierStartDoNotCount() {
        var watch = FrameWatch()
        watch.frameArrived(at: 5)
        watch.frameHandled(at: 5.1)

        #expect(!watch.isStalled(runningSince: 10, at: 11.9))
        #expect(watch.isStalled(runningSince: 10, at: 12))
    }
}

struct CameraStatusTests {
    @Test func startAfterAFailureIsARetry() {
        #expect(CameraStatus.unavailable.followed(by: .starting) == .retrying)
        #expect(CameraStatus.stopped.followed(by: .starting) == .starting)
        #expect(CameraStatus.denied.followed(by: .starting) == .starting)
    }

    @Test func aRetryEndsWithTheNextStatus() {
        for status in [CameraStatus.running, .unavailable, .denied, .stopped] {
            #expect(CameraStatus.retrying.followed(by: status) == status)
        }
        #expect(CameraStatus.starting.followed(by: .running) == .running)
    }
}

/// The camera throws an exception that Swift cannot catch when a duration is outside its ranges.
struct FrameDurationTests {
    private let slow = CMTime(value: 1, timescale: 15)
    private let fast = CMTime(value: 1, timescale: 30)

    @Test func supportedDurationIsKept() {
        let ranges = [CMTime(value: 1, timescale: 60)...CMTime(value: 1, timescale: 1)]

        #expect(CameraSession.frameDuration(slow, in: ranges) == slow)
        #expect(CameraSession.frameDuration(fast, in: ranges) == fast)
    }

    @Test func durationIsClampedToTheNearestRange() {
        // A camera that rounds: a fifteenth is a little longer than its longest duration.
        let longest = CMTime(value: 666_666, timescale: 10_000_000)
        let ranges = [
            CMTime(value: 1, timescale: 60)...CMTime(value: 1, timescale: 50),
            CMTime(value: 333_333, timescale: 10_000_000)...longest,
        ]

        #expect(CameraSession.frameDuration(slow, in: ranges) == longest)
        #expect(CameraSession.frameDuration(fast, in: ranges) == fast)
        #expect(CameraSession.frameDuration(slow, in: []) == nil)
    }
}
