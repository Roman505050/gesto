import AppKit
import Observation

enum StatusText {
    /// The first line that applies.
    static func line(
        isEnabled: Bool, isAnyGestureOn: Bool, phase: Phase, camera: CameraStatus, isOnCall: Bool
    ) -> String {
        if isEnabled, !isAnyGestureOn { return "Усі жести вимкнено в налаштуваннях." }
        if phase == .off { return "Вимкнено. Камера не працює." }
        if camera == .denied { return "Немає дозволу на камеру." }
        if isOnCall { return "Дзвінок. Камера вимкнена." }
        if phase == .waiting { return "Чекаю на музику. Камера вимкнена." }
        if camera == .unavailable || camera == .retrying { return "Камера недоступна." }
        if camera != .running { return "Чую музику, вмикаю камеру…" }

        switch phase {
        case .cooling(let secondsLeft): return "Тиша. Вимкну камеру за \(secondsLeft) с."
        case .gesturing: return "Бачу палець."
        case .off, .waiting, .watching: return "Камера дивиться. Крути вказівним пальцем."
        }
    }
}

enum MenuIcon {
    case off, idle, on

    init(phase: Phase, camera: CameraStatus) {
        if phase == .off {
            self = .off
        } else {
            self = camera == .starting || camera == .running ? .on : .idle
        }
    }
}

/// The icon in the menu bar and its menu. A right click only pauses and resumes.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let state: AppState
    private let loginItem: LoginItem
    private let openSettings: () -> Void

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let dot = DotView(color: .systemGreen)
    private let palm = StatusMenu.menuBarImage("palm", orSymbol: "hand.raised")
    private let palmOff = StatusMenu.menuBarImage("palm-off", orSymbol: "hand.raised.slash")

    private let menu = NSMenu()
    private let header = MenuHeaderView()
    private let turnSlider = TurnSliderView()
    private lazy var permissionsItem = item("Відкрити дозволи…", #selector(openPermissions))
    private lazy var pauseItem = item("", #selector(toggle))
    private lazy var loginMenuItem = item("Запускати при вході", #selector(toggleLogin))

    init(state: AppState, loginItem: LoginItem, openSettings: @escaping () -> Void) {
        self.state = state
        self.loginItem = loginItem
        self.openSettings = openSettings
        super.init()

        setUpButton()
        setUpMenu()
        runOnChange { [weak self] in self?.showIcon() }
        runOnChange { [weak self] in self?.showState() }
    }

    /// The symbol stands in for a file that cannot be loaded: without any image the app would be invisible.
    static func menuBarImage(_ name: String, orSymbol symbol: String) -> NSImage? {
        guard let image = Bundle.main.url(forResource: name, withExtension: "svg").flatMap(NSImage.init(contentsOf:))
        else { return NSImage(systemSymbolName: symbol, accessibilityDescription: "Gesto") }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        image.accessibilityDescription = "Gesto"
        return image
    }

    // MARK: - Icon

    private func setUpButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])

        dot.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(dot)
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 5),
            dot.heightAnchor.constraint(equalToConstant: 5),
            dot.centerXAnchor.constraint(equalTo: button.centerXAnchor, constant: 6),
            dot.centerYAnchor.constraint(equalTo: button.centerYAnchor, constant: 6),
        ])
    }

    private func showIcon() {
        let icon = MenuIcon(phase: state.phase, camera: state.camera)
        statusItem.button?.image = icon == .off ? palmOff : palm
        dot.isHidden = icon != .on
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            state.toggle()
        } else {
            // With the menu set all the time a right click would open it too.
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
        }
    }

    // MARK: - Menu

    private func setUpMenu() {
        menu.delegate = self
        menu.autoenablesItems = false

        header.onToggle = { [weak self] in self?.state.toggle() }
        turnSlider.onChange = { [weak self] in self?.state.settings.percentPerTurn = $0 }
        // The combination is shown as it was recorded, whichever keyboard layout is on.
        pauseItem.allowsAutomaticKeyEquivalentLocalization = false

        menu.items = [
            item(showing: header),
            permissionsItem,
            .separator(),
            pauseItem,
            item(showing: turnSlider),
            .separator(),
            loginMenuItem,
            item("Налаштування…", #selector(showSettings), key: ","),
            .separator(),
            item("Вийти з Gesto", #selector(quit), key: "q"),
        ]
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func item(showing view: NSView) -> NSMenuItem {
        let item = NSMenuItem()
        view.frame.size = view.fittingSize
        item.view = view
        return item
    }

    private func showState() {
        let isEnabled = state.settings.isEnabled
        header.show(
            isEnabled: isEnabled,
            status: StatusText.line(
                isEnabled: isEnabled, isAnyGestureOn: state.isAnyGestureOn, phase: state.phase, camera: state.camera,
                isOnCall: state.isOnCall),
            color: statusColor)
        permissionsItem.isHidden = !state.isPermissionMissing

        let hotkey = state.settings.hotkey
        pauseItem.title = isEnabled ? "Призупинити жести" : "Відновити жести"
        pauseItem.keyEquivalent = state.isHotkeyTaken ? "" : hotkey.menuKey
        pauseItem.keyEquivalentModifierMask = hotkey.menuModifiers

        turnSlider.show(percent: state.settings.percentPerTurn)
        loginMenuItem.state = loginItem.isEnabled ? .on : .off
    }

    /// Green while the camera watches, orange while it is about to start or stop.
    private var statusColor: NSColor {
        switch (state.camera, state.phase) {
        case (.starting, _), (.running, .cooling): .systemOrange
        case (.running, _): .systemGreen
        default: .tertiaryLabelColor
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        loginItem.forgetProblem()
        loginItem.refresh()
    }

    func menuDidClose(_ menu: NSMenu) {
        statusItem.menu = nil
    }

    @objc private func toggle() {
        state.toggle()
    }

    @objc private func openPermissions() {
        state.openCameraPermission()
    }

    @objc private func toggleLogin() {
        loginItem.set(!loginItem.isEnabled)
        if loginItem.problem != nil {
            // The settings window has the room to say what went wrong.
            openSettings()
        }
    }

    @objc private func showSettings() {
        openSettings()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

/// Runs the block now and again after every change of the observed values it reads.
@MainActor
private func runOnChange(_ apply: @escaping @MainActor () -> Void) {
    withObservationTracking(apply) {
        // It comes before the value changes.
        DispatchQueue.main.async { runOnChange(apply) }
    }
}

/// Over the icon and not a part of it: a template image has one colour, and the dot keeps its own.
private final class DotView: NSView {
    var color: NSColor {
        didSet { needsDisplay = true }
    }

    init(color: NSColor) {
        self.color = color
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }

    /// Clicks belong to the button below.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private enum MenuLayout {
    static let width: CGFloat = 320
    static let margin: CGFloat = 14
}

/// The top of the menu: what the app is, its switch, and what it is doing.
final class MenuHeaderView: NSView {
    var onToggle: (() -> Void)?

    private let subtitle = NSTextField(labelWithString: "")
    private let status = NSTextField(labelWithString: "")
    private let dot = DotView(color: .tertiaryLabelColor)
    private let toggle = NSSwitch()

    init() {
        super.init(frame: .zero)

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        let title = NSTextField(labelWithString: "Gesto")
        title.font = .systemFont(ofSize: 14, weight: .bold)
        subtitle.font = .systemFont(ofSize: 12)
        subtitle.textColor = .secondaryLabelColor
        status.font = .systemFont(ofSize: 12)
        toggle.target = self
        toggle.action = #selector(toggled)
        toggle.setAccessibilityLabel("Жести")

        let names = NSStackView(views: [title, subtitle])
        names.orientation = .vertical
        names.alignment = .leading
        names.spacing = 1

        let top = NSStackView(views: [icon, names, NSView(), toggle])
        top.spacing = 10
        let bottom = NSStackView(views: [dot, status])
        bottom.spacing = 7
        let rows = NSStackView(views: [top, bottom])
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 9
        rows.edgeInsets = NSEdgeInsets(top: 6, left: MenuLayout.margin, bottom: 6, right: MenuLayout.margin)
        rows.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rows)

        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 38),
            icon.heightAnchor.constraint(equalToConstant: 38),
            dot.widthAnchor.constraint(equalToConstant: 8),
            dot.heightAnchor.constraint(equalToConstant: 8),
            top.widthAnchor.constraint(equalToConstant: MenuLayout.width - 2 * MenuLayout.margin),
            rows.widthAnchor.constraint(equalToConstant: MenuLayout.width),
            rows.leadingAnchor.constraint(equalTo: leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: trailingAnchor),
            rows.topAnchor.constraint(equalTo: topAnchor),
            rows.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(isEnabled: Bool, status line: String, color: NSColor) {
        dot.color = color
        subtitle.stringValue = isEnabled ? "Жести ввімкнено" : "Жести на паузі"
        status.stringValue = line
        toggle.state = isEnabled ? .on : .off
    }

    @objc private func toggled() {
        onToggle?()
    }
}

/// How much one turn changes the volume.
final class TurnSliderView: NSView {
    var onChange: ((Int) -> Void)?

    private let value = NSTextField(labelWithString: "")
    private let slider = NSSlider()

    init() {
        super.init(frame: .zero)

        let title = NSTextField(labelWithString: "Один оберт")
        title.font = .systemFont(ofSize: 12)
        value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)

        let range = SettingsStore.turnRange
        slider.minValue = Double(range.lowerBound)
        slider.maxValue = Double(range.upperBound)
        slider.numberOfTickMarks = range.count / SettingsStore.turnStep + 1
        slider.allowsTickMarkValuesOnly = true
        slider.target = self
        slider.action = #selector(moved)
        slider.setAccessibilityLabel("Один оберт")

        let top = NSStackView(views: [title, NSView(), value])
        let rows = NSStackView(views: [top, slider])
        rows.orientation = .vertical
        rows.spacing = 3
        rows.edgeInsets = NSEdgeInsets(top: 5, left: MenuLayout.margin, bottom: 5, right: MenuLayout.margin)
        rows.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rows)

        NSLayoutConstraint.activate([
            top.widthAnchor.constraint(equalToConstant: MenuLayout.width - 2 * MenuLayout.margin),
            slider.widthAnchor.constraint(equalTo: top.widthAnchor),
            rows.widthAnchor.constraint(equalToConstant: MenuLayout.width),
            rows.leadingAnchor.constraint(equalTo: leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: trailingAnchor),
            rows.topAnchor.constraint(equalTo: topAnchor),
            rows.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(percent: Int) {
        value.stringValue = "\(percent)%"
        slider.integerValue = percent
    }

    @objc private func moved() {
        onChange?(slider.integerValue)
    }
}
