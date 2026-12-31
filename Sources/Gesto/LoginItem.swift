import Observation
import ServiceManagement

/// The part of `SMAppService` used here, so that tests need not touch the real one.
protocol LoginService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginService {}

/// Whether macOS starts the app at login. Off until the user turns it on.
@MainActor
@Observable
final class LoginItem {
    /// What the system says, not what was asked for.
    private(set) var isEnabled = false
    /// Why the last change did not work.
    private(set) var problem: String?

    @ObservationIgnored private let service: any LoginService

    init(service: any LoginService = SMAppService.mainApp) {
        self.service = service
    }

    func forgetProblem() {
        problem = nil
    }

    /// The user can also change it in System Settings, so ask again whenever it is shown.
    func refresh() {
        let isEnabledNow = service.status == .enabled
        if isEnabledNow != isEnabled {
            // The problem was about the state before.
            problem = nil
        }
        isEnabled = isEnabledNow
    }

    func set(_ enabled: Bool) {
        var failure: String?
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            failure = "Не вдалося змінити: \(error.localizedDescription)"
        }
        if enabled, service.status == .requiresApproval {
            failure = "Дозволь Gesto в Системних параметрах: Загальні → Автозапуск."
        }
        refresh()
        problem = isEnabled == enabled ? nil : failure
    }
}
