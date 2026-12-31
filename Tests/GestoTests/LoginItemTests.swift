import Foundation
import ServiceManagement
import Testing

@testable import Gesto

@MainActor
struct LoginItemTests {
    /// Stands in for the system: no test may register a real login item.
    private final class FakeService: LoginService {
        var status = SMAppService.Status.notRegistered
        var isRefusing = false

        func register() throws { try change(to: .enabled) }
        func unregister() throws { try change(to: .notRegistered) }

        private func change(to new: SMAppService.Status) throws {
            if isRefusing { throw CocoaError(.featureUnsupported) }
            status = new
        }
    }

    private let service = FakeService()

    @Test func showsWhatTheSystemSays() {
        let item = LoginItem(service: service)
        item.set(true)
        #expect(item.isEnabled)
        #expect(item.problem == nil)

        item.set(false)
        #expect(!item.isEnabled)
        #expect(item.problem == nil)
    }

    @Test(arguments: [true, false])
    func failureIsKeptUntilAnAttemptWorks(turningOn: Bool) {
        service.status = turningOn ? .notRegistered : .enabled
        service.isRefusing = true
        let item = LoginItem(service: service)
        item.refresh()

        item.set(turningOn)
        #expect(item.isEnabled == !turningOn)
        #expect(item.problem != nil)

        // The window that shows the problem asks again as it appears.
        item.refresh()
        #expect(item.problem != nil)

        service.isRefusing = false
        item.set(turningOn)
        #expect(item.isEnabled == turningOn)
        #expect(item.problem == nil)
    }

    @Test func problemGoesWhenTheSystemChangesItsMind() {
        service.isRefusing = true
        let item = LoginItem(service: service)
        item.set(true)
        #expect(item.problem != nil)

        service.status = .enabled
        item.refresh()

        #expect(item.isEnabled)
        #expect(item.problem == nil)
    }

    @Test func openingTheMenuForgetsAnOldProblem() {
        service.status = .enabled
        service.isRefusing = true
        let item = LoginItem(service: service)
        item.refresh()
        item.set(false)
        #expect(item.problem != nil)

        item.forgetProblem()

        #expect(item.problem == nil)
        #expect(item.isEnabled)
    }
}
