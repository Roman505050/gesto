import AppKit

@main
@MainActor
enum GestoApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        // NSApplication holds its delegate weakly.
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = AppState()
    private let loginItem = LoginItem()
    private lazy var settingsWindow = SettingsWindow(state: state, loginItem: loginItem)
    private var statusMenu: StatusMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusMenu = StatusMenu(state: state, loginItem: loginItem) { [weak self] in
            self?.settingsWindow.show()
        }
        state.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        state.shutDown()
    }
}
