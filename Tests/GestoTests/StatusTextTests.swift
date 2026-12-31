import Testing

@testable import Gesto

struct StatusTextTests {
    @Test func offSaysTheCameraDoesNotWork() {
        #expect(line(.off, .stopped, isEnabled: false) == "Вимкнено. Камера не працює.")
    }

    @Test func deniedCamera() {
        #expect(line(.watching, .denied) == "Немає дозволу на камеру.")
    }

    @Test func call() {
        #expect(line(.waiting, .stopped, isOnCall: true) == "Дзвінок. Камера вимкнена.")
    }

    @Test func waiting() {
        #expect(line(.waiting, .stopped) == "Чекаю на музику. Камера вимкнена.")
    }

    @Test func unavailableCamera() {
        #expect(line(.watching, .unavailable) == "Камера недоступна.")
    }

    @Test func aRetryLooksUnavailable() {
        #expect(line(.watching, .retrying) == "Камера недоступна.")
        #expect(MenuIcon(phase: .watching, camera: .retrying) == .idle)
    }

    @Test func starting() {
        #expect(line(.watching, .starting) == "Чую музику, вмикаю камеру…")
    }

    @Test func coolingCountsDown() {
        #expect(line(.cooling(secondsLeft: 7), .running) == "Тиша. Вимкну камеру за 7 с.")
    }

    @Test func gesturing() {
        #expect(line(.gesturing, .running) == "Бачу палець.")
    }

    @Test func watching() {
        #expect(line(.watching, .running) == "Камера дивиться. Крути вказівним пальцем.")
    }

    @Test func offBeatsAMissingPermission() {
        #expect(line(.off, .denied, isEnabled: false) == "Вимкнено. Камера не працює.")
    }

    @Test func missingPermissionBeatsWaiting() {
        #expect(line(.waiting, .denied) == "Немає дозволу на камеру.")
    }

    @Test func noGestureOn() {
        #expect(line(.off, .stopped, isAnyGestureOn: false) == "Усі жести вимкнено в налаштуваннях.")
    }

    @Test func offBeatsNoGestureOn() {
        #expect(line(.off, .stopped, isEnabled: false, isAnyGestureOn: false) == "Вимкнено. Камера не працює.")
    }

    @Test func noGestureOnBeatsAMissingPermission() {
        #expect(line(.off, .denied, isAnyGestureOn: false) == "Усі жести вимкнено в налаштуваннях.")
    }

    @Test func iconIsOnOnlyWithTheCamera() {
        #expect(MenuIcon(phase: .watching, camera: .unavailable) == .idle)
        #expect(MenuIcon(phase: .watching, camera: .starting) == .on)
        #expect(MenuIcon(phase: .watching, camera: .running) == .on)
        #expect(MenuIcon(phase: .waiting, camera: .stopped) == .idle)
        #expect(MenuIcon(phase: .off, camera: .stopped) == .off)
    }

    private func line(
        _ phase: Phase, _ camera: CameraStatus, isEnabled: Bool = true, isAnyGestureOn: Bool = true,
        isOnCall: Bool = false
    ) -> String {
        StatusText.line(
            isEnabled: isEnabled, isAnyGestureOn: isAnyGestureOn, phase: phase, camera: camera, isOnCall: isOnCall)
    }
}
