import AppKit
import CoreMedia
import Observation
import os

/// Joins the parts: sound decides whether the camera watches, and what it sees turns the volume.
@MainActor
@Observable
final class AppState {
    private static let tickInterval: TimeInterval = 0.5
    /// A camera that did not open is tried again after this long.
    private static let retryInterval: TimeInterval = 5
    /// The camera slows down this long after the hand is gone.
    private static let fastDuration: TimeInterval = 1

    let settings = SettingsStore()

    private(set) var phase = Phase.off
    private(set) var camera = CameraStatus.stopped
    private(set) var isOnCall = false
    /// Another app holds the combination from the settings.
    private(set) var isHotkeyTaken = false
    private(set) var today = DayCounter()

    var isAnyGestureOn: Bool { gestures.contains { settings[keyPath: $0.isOn] } }
    var isPermissionMissing: Bool { camera == .denied }

    /// Every gesture with the switch that turns it on. A new gesture is one more line here.
    @ObservationIgnored private lazy var gestures: [(gesture: any Gesture, isOn: KeyPath<SettingsStore, Bool>)] = [
        (TwirlGesture { [weak self] in self?.turnVolume(by: $0) }, \.twirlEnabled)
    ]

    @ObservationIgnored private var machine = PhaseMachine()
    @ObservationIgnored private var stepper = VolumeStepper(percentPerTurn: 0)
    @ObservationIgnored private var volume = SystemVolume()
    @ObservationIgnored private let hotkey = Hotkey()
    @ObservationIgnored private let cameraSession = CameraSession()
    @ObservationIgnored private let audioQueue = DispatchQueue(label: "local.gesto.audio", qos: .utility)
    /// Runs from `start()` to `shutDown()`.
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var isReadingAudio = false
    /// Held while the camera is needed, so that App Nap does not put off the moment it stops.
    @ObservationIgnored private var wakefulness: (any NSObjectProtocol)?
    @ObservationIgnored private var retryTime: TimeInterval = 0
    @ObservationIgnored private var isFast = false
    /// Frame time, not the clock's.
    @ObservationIgnored private var handLastSeen: TimeInterval = 0

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Shows no prompt: the camera asks when it is first needed.
    func start() {
        hotkey.onPress = { [weak self] in self?.toggle() }
        resumeHotkey()

        let feed = HandFeed { [weak self] in self?.handle($0) }
        cameraSession.onFrame = feed.receive
        cameraSession.onStatus = { [weak self] in self?.cameraChanged(to: $0) }

        let timer = Timer(timeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 0.1
        // The common modes keep it going while the menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        applySettings()
    }

    /// Turning off stops the camera before this returns.
    func toggle() {
        settings.isEnabled.toggle()
        refresh()
    }

    func shutDown() {
        timer?.invalidate()
        timer = nil
        cameraSession.stop()
        stayAwake(false)
        hotkey.unregister()
    }

    /// Once denied, the camera cannot be asked for again: only System Settings can allow it.
    func openCameraPermission() {
        let address = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Camera"
        if let url = URL(string: address) {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Hotkey

    /// `false` if the combination cannot be used or is taken; the one before it then stays.
    func setHotkey(_ combo: HotkeyCombo) -> Bool {
        guard hotkey.register(combo) else { return false }
        settings.hotkey = combo
        isHotkeyTaken = false
        return true
    }

    /// Lets the settings window see the combination as an ordinary key press.
    func suspendHotkey() {
        hotkey.unregister()
    }

    func resumeHotkey() {
        isHotkeyTaken = !hotkey.register(settings.hotkey)
    }

    // MARK: - Settings

    private func applySettings() {
        watchSettings()
        stepper.percentPerTurn = settings.percentPerTurn
        for (gesture, isOn) in gestures where !settings[keyPath: isOn] {
            gesture.reset()
        }
        refresh()
    }

    /// Notices one change and is then set up again. `isEnabled` is not here: it changes only through `toggle()`.
    private func watchSettings() {
        withObservationTracking {
            _ = (
                settings.percentPerTurn, settings.soundSource, settings.selectedApps, settings.pauseOnCalls,
                settings.quietDelay
            )
            for (_, isOn) in gestures {
                _ = settings[keyPath: isOn]
            }
        } onChange: { [weak self] in
            // It comes before the value changes.
            DispatchQueue.main.async { self?.applySettings() }
        }
    }

    // MARK: - Sound decides about the camera

    private func refresh() {
        checkPermissions()
        cameraSession.checkFrames()
        guard settings.isEnabled, isAnyGestureOn else { return update(with: []) }
        // A read in work ends with the settings of that moment, so it serves this call too.
        guard !isReadingAudio else { return }

        isReadingAudio = true
        audioQueue.async { [weak self] in
            let processes = AudioWatcher.currentProcesses()
            DispatchQueue.main.async {
                self?.isReadingAudio = false
                self?.update(with: processes)
            }
        }
    }

    /// Only silent checks.
    private func checkPermissions() {
        // A stopped camera says nothing about its permission.
        let isDenied = CameraSession.isDenied
        if isDenied, camera == .stopped {
            camera = .denied
        } else if !isDenied, camera == .denied {
            camera = .stopped
        }
    }

    private func update(with processes: [AudioProcess]) {
        // The app may have been shut down while the processes were read.
        guard timer != nil else { return }

        let activity = AudioActivity(
            processes: processes, source: settings.soundSource, selectedApps: settings.selectedApps, ownPID: getpid())
        isOnCall = activity.isMicrophoneBusy && settings.pauseOnCalls
        phase = machine.update(
            PhaseInput(
                isEnabled: settings.isEnabled, isAnyGestureOn: isAnyGestureOn,
                isSoundPlaying: activity.isSoundPlaying, isOnCall: isOnCall,
                isGestureActive: gestures.contains { $0.gesture.isActive },
                quietDelay: TimeInterval(settings.quietDelay)),
            at: now)
        driveCamera()
        stayAwake(phase.needsCamera)
    }

    private func stayAwake(_ awake: Bool) {
        if awake, wakefulness == nil {
            wakefulness = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "The camera watches")
        } else if !awake, let wakefulness {
            ProcessInfo.processInfo.endActivity(wakefulness)
            self.wakefulness = nil
        }
    }

    private func driveCamera() {
        switch camera {
        case .stopped where phase.needsCamera:
            cameraSession.start()
        case .unavailable where phase.needsCamera && now >= retryTime:
            cameraSession.start()
        case .starting, .retrying, .running, .unavailable:
            if !phase.needsCamera {
                cameraSession.stop()
            }
        case .stopped, .denied:
            break
        }
    }

    private func cameraChanged(to status: CameraStatus) {
        camera = camera.followed(by: status)
        if status == .unavailable {
            retryTime = now + Self.retryInterval
        }
        if status != .running {
            forgetHand()
        }
    }

    // MARK: - The hand turns the volume

    private func handle(_ frame: HandFrame) {
        // The last frame may come after the camera was stopped.
        guard camera == .running else { return }

        for (gesture, isOn) in gestures where settings[keyPath: isOn] {
            let wasActive = gesture.isActive
            gesture.process(frame)
            if gesture.isActive, !wasActive {
                today.add(gestures: 1, steps: 0, on: .now)
            }
        }

        if !frame.hands.isEmpty {
            handLastSeen = frame.time
            setFast(true)
        } else if frame.time - handLastSeen >= Self.fastDuration {
            setFast(false)
        }
    }

    private func turnVolume(by degrees: Double) {
        let steps = stepper.steps(forTurn: degrees)
        guard steps != 0, volume.change(by: steps) else { return }
        today.add(gestures: 0, steps: abs(steps), on: .now)
    }

    private func forgetHand() {
        gestures.forEach { $0.gesture.reset() }
        stepper.reset()
        setFast(false)
    }

    private func setFast(_ fast: Bool) {
        guard fast != isFast else { return }
        isFast = fast
        cameraSession.setFast(fast)
    }
}

/// Finds the hands on the capture queue and hands them to the main thread, never more than one frame at a time.
private final class HandFeed {
    private let tracker = HandTracker()
    private let deliver: @MainActor (HandFrame) -> Void
    /// The newest frame the main thread has not taken yet.
    private let waiting = OSAllocatedUnfairLock<HandFrame?>(initialState: nil)

    init(deliver: @escaping @MainActor (HandFrame) -> Void) {
        self.deliver = deliver
    }

    func receive(_ buffer: CMSampleBuffer) {
        let frame = tracker.frame(from: buffer)
        let isOnItsWay = waiting.withLock { waiting in
            defer { waiting = frame }
            return waiting != nil
        }
        guard !isOnItsWay else { return }

        DispatchQueue.main.async {
            let newest = self.waiting.withLock { waiting in
                defer { waiting = nil }
                return waiting
            }
            if let newest {
                self.deliver(newest)
            }
        }
    }
}
