import AVFoundation
import os

/// Remembers which start of the camera still counts: a stop, or a later start, makes the earlier ones stale.
struct CameraIntent {
    private var lastTicket = 0
    private var current: Int?

    mutating func start() -> Int {
        lastTicket += 1
        current = lastTicket
        return lastTicket
    }

    mutating func stop() {
        current = nil
    }

    func isCurrent(_ ticket: Int) -> Bool {
        current == ticket
    }
}

/// Tells a camera that sends frames from one that only says it runs. Time is always passed in, and it is the time a
/// frame came at, not the frame's own.
struct FrameWatch {
    /// A running camera may be without a frame for this long.
    static let patience: TimeInterval = 2

    private var lastActivity: TimeInterval?
    /// The next frame cannot come while one is being handled, and the first one takes seconds.
    private var isHandling = false

    mutating func frameArrived(at now: TimeInterval) {
        lastActivity = now
        isHandling = true
    }

    mutating func frameHandled(at now: TimeInterval) {
        lastActivity = now
        isHandling = false
    }

    func isStalled(runningSince start: TimeInterval, at now: TimeInterval) -> Bool {
        !isHandling && now - max(start, lastActivity ?? start) >= Self.patience
    }
}

enum CameraStatus: Equatable {
    case stopped, starting, running, denied, unavailable
    /// Starting again after it was unavailable, which it still is to the user.
    case retrying

    /// What a new status of the camera means after this one.
    func followed(by status: CameraStatus) -> CameraStatus {
        self == .unavailable && status == .starting ? .retrying : status
    }
}

/// The built-in camera. Whatever is in flight, after `stop()` it ends up off.
///
/// `start()`, `stop()` and `checkFrames()` are called on the main thread. Set the callbacks before the first start.
final class CameraSession {
    /// Called on the main queue.
    var onStatus: ((CameraStatus) -> Void)?
    /// Called on the capture queue. A call already in work when `stop()` comes may still finish after it, so whoever
    /// uses its result on the main thread checks that the camera is still wanted.
    var onFrame: ((CMSampleBuffer) -> Void)?

    /// Everything that belongs to one start.
    private struct Capture {
        var ticket: Int
        var device: AVCaptureDevice
        var session: AVCaptureSession
        /// The output holds its delegate weakly.
        var receiver: FrameReceiver
        var observers: [NSObjectProtocol] = []
        var suspension: NSKeyValueObservation?
    }

    /// The user has refused the camera. Asks the system without a prompt.
    static var isDenied: Bool {
        [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video))
    }

    private let sessionQueue = DispatchQueue(label: "local.gesto.camera.session")
    private let captureQueue = DispatchQueue(label: "local.gesto.camera.capture", qos: .userInteractive)
    private let intent = OSAllocatedUnfairLock(initialState: CameraIntent())
    /// Written on the capture queue, read on the main thread.
    private let frameWatch = OSAllocatedUnfairLock(initialState: FrameWatch())
    /// Since when the camera has been reported as running. Used only on the main thread.
    private var runningSince: TimeInterval?
    // Used only on the session queue.
    private var capture: Capture?
    private var isFast = false

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func start() {
        dispatchPrecondition(condition: .onQueue(.main))
        let ticket = intent.withLock { $0.start() }
        setStatus(.starting)
        sessionQueue.async {
            self.close()
            self.authorize(ticket)
        }
    }

    /// Returns at once. Frames still queued are stale and dropped; the one already in `onFrame` may still finish.
    func stop() {
        dispatchPrecondition(condition: .onQueue(.main))
        end(with: .stopped)
    }

    /// Closes a camera that says it runs but sends no frames, as `.unavailable`. To be called every now and then.
    func checkFrames() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let runningSince,
            frameWatch.withLock({ $0.isStalled(runningSince: runningSince, at: Self.now) })
        else { return }
        end(with: .unavailable)
    }

    /// Changes the frame rate of the running camera, and of later starts.
    func setFast(_ fast: Bool) {
        sessionQueue.async {
            self.isFast = fast
            if let device = self.capture?.device {
                self.applyFrameRate(to: device)
            }
        }
    }

    private func end(with status: CameraStatus) {
        intent.withLock { $0.stop() }
        sessionQueue.async { self.close() }
        setStatus(status)
    }

    private func setStatus(_ status: CameraStatus) {
        runningSince = status == .running ? Self.now : nil
        onStatus?(status)
    }

    private func isCurrent(_ ticket: Int) -> Bool {
        intent.withLock { $0.isCurrent(ticket) }
    }

    private func report(_ status: CameraStatus, for ticket: Int) {
        DispatchQueue.main.async {
            // Asked here and not earlier: a stop may have come in between.
            guard self.isCurrent(ticket) else { return }
            self.setStatus(status)
        }
    }

    // MARK: - On the session queue

    private func authorize(_ ticket: Int) {
        guard isCurrent(ticket) else { return }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            open(ticket)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { isGranted in
                self.sessionQueue.async {
                    if isGranted {
                        self.open(ticket)
                    } else {
                        self.report(.denied, for: ticket)
                    }
                }
            }
        default:
            report(.denied, for: ticket)
        }
    }

    private func open(_ ticket: Int) {
        guard isCurrent(ticket) else { return }
        // With the lid closed the camera is there, but suspended.
        guard let device = Self.builtInCamera(), !device.isSuspended,
            let capture = makeCapture(of: device, for: ticket)
        else {
            return report(.unavailable, for: ticket)
        }

        self.capture = capture
        // Opening the device and starting it both take long enough for a stop to come in between.
        guard isCurrent(ticket) else { return close() }
        capture.session.startRunning()
        guard isCurrent(ticket) else { return close() }

        guard capture.session.isRunning, !device.isSuspended else { return fail(ticket) }
        applyFrameRate(to: device)
        report(.running, for: ticket)
    }

    private func fail(_ ticket: Int) {
        guard capture?.ticket == ticket else { return }
        close()
        report(.unavailable, for: ticket)
    }

    private func close() {
        guard let capture else { return }
        // Before the stop, which would pass for a failure. A failure already on its way finds no capture of its ticket.
        capture.observers.forEach(NotificationCenter.default.removeObserver)
        capture.suspension?.invalidate()
        capture.session.stopRunning()
        self.capture = nil
    }

    private func makeCapture(of device: AVCaptureDevice, for ticket: Int) -> Capture? {
        let session = AVCaptureSession()
        let output = AVCaptureVideoDataOutput()
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input),
            session.canAddOutput(output)
        else { return nil }

        let receiver = FrameReceiver { [weak self] buffer in
            guard let self, self.isCurrent(ticket) else { return }
            self.frameWatch.withLock { $0.frameArrived(at: Self.now) }
            self.onFrame?(buffer)
            self.frameWatch.withLock { $0.frameHandled(at: Self.now) }
        }
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(receiver, queue: captureQueue)

        session.beginConfiguration()
        session.addInput(input)
        session.addOutput(output)
        if session.canSetSessionPreset(.vga640x480) {
            session.sessionPreset = .vga640x480
        }
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        session.commitConfiguration()

        var capture = Capture(ticket: ticket, device: device, session: session, receiver: receiver)
        capture.observers = [
            observe(AVCaptureSession.runtimeErrorNotification, of: session, for: ticket),
            observe(AVCaptureSession.wasInterruptedNotification, of: session, for: ticket),
            observe(AVCaptureSession.didStopRunningNotification, of: session, for: ticket),
            observe(AVCaptureDevice.wasDisconnectedNotification, of: device, for: ticket),
        ]
        capture.suspension = device.observe(\.isSuspended, options: .new) { [weak self] _, change in
            guard change.newValue == true else { return }
            self?.sessionQueue.async { self?.fail(ticket) }
        }
        return capture
    }

    private func observe(_ failure: Notification.Name, of object: AnyObject, for ticket: Int) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: failure, object: object, queue: nil) { [weak self] _ in
            self?.sessionQueue.async { self?.fail(ticket) }
        }
    }

    private func applyFrameRate(to device: AVCaptureDevice) {
        let wanted = CMTime(value: 1, timescale: isFast ? 30 : 15)
        let ranges = device.activeFormat.videoSupportedFrameRateRanges.map { $0.minFrameDuration...$0.maxFrameDuration }
        guard let duration = Self.frameDuration(wanted, in: ranges), (try? device.lockForConfiguration()) != nil else {
            return
        }
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration
        device.unlockForConfiguration()
    }

    /// The supported duration nearest to the wanted one.
    static func frameDuration(_ wanted: CMTime, in ranges: [ClosedRange<CMTime>]) -> CMTime? {
        func distance(_ duration: CMTime) -> CMTime {
            CMTimeAbsoluteValue(duration - wanted)
        }
        return ranges
            .map { min(max(wanted, $0.lowerBound), $0.upperBound) }
            .min { distance($0) < distance($1) }
    }

    private static func builtInCamera() -> AVCaptureDevice? {
        let cameras = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera], mediaType: .video, position: .unspecified)
        // An iPhone nearby passes for a built-in camera in apps that do not opt in to Continuity Camera.
        return cameras.devices.first { !$0.isContinuityCamera }
    }
}

private final class FrameReceiver: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let onFrame: (CMSampleBuffer) -> Void

    init(onFrame: @escaping (CMSampleBuffer) -> Void) {
        self.onFrame = onFrame
    }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        onFrame(buffer)
    }
}
