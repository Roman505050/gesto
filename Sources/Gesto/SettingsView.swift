import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The settings window: one at a time, made when it is first needed.
@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let state: AppState
    private let loginItem: LoginItem
    private let recorder: HotkeyRecorder
    private lazy var window = makeWindow()

    init(state: AppState, loginItem: LoginItem) {
        self.state = state
        self.loginItem = loginItem
        recorder = HotkeyRecorder(state: state)
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        loginItem.refresh()
    }

    /// Also when the window closes: the keys pressed from now on are not meant for the recorder.
    func windowDidResignKey(_ notification: Notification) {
        recorder.stop()
    }

    private func makeWindow() -> NSWindow {
        let view = SettingsView(state: state, settings: state.settings, loginItem: loginItem, recorder: recorder)
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Налаштування Gesto"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }
}

struct SettingsView: View {
    let state: AppState
    @Bindable var settings: SettingsStore
    let loginItem: LoginItem
    let recorder: HotkeyRecorder

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 14) {
            row("Жести") {
                Toggle("оберт пальця: гучність", isOn: $settings.twirlEnabled)
            }
            row("Шорткат паузи") {
                HotkeyRow(state: state, recorder: recorder)
            }
            row("Вмикати камеру") {
                Picker("Вмикати камеру", selection: $settings.soundSource) {
                    Text("коли грає будь-який звук").tag(SoundSource.any)
                    Text("тільки для вибраних програм").tag(SoundSource.selectedApps)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                AppList(bundleIDs: $settings.selectedApps)
                    .padding(.leading, 20)
                    .foregroundStyle(settings.soundSource == .any ? .secondary : .primary)
                    .disabled(settings.soundSource == .any)
            }
            row("Дзвінки") {
                Toggle("пауза, поки зайнятий мікрофон", isOn: $settings.pauseOnCalls)
            }
            row("Після тиші") {
                HStack(spacing: 6) {
                    Text("вимкнути камеру через")
                    Picker("Після тиші", selection: $settings.quietDelay) {
                        ForEach(SettingsStore.quietDelays, id: \.self) { Text("\($0) с") }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            row("Один оберт") {
                TurnSlider(percent: $settings.percentPerTurn)
            }
            row("Запуск") {
                Toggle(
                    "запускати при вході в систему",
                    isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.set($0) }))
                if let problem = loginItem.problem {
                    Note(problem, isProblem: true)
                }
            }
            row("Сьогодні") {
                let counts = state.today.counts(on: .now)
                Text("жестів: \(counts.gestures), кроків гучності: \(counts.steps)")
                    .monospacedDigit()
            }
        }
        .toggleStyle(.checkbox)
        .padding(20)
        .frame(width: 460, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        GridRow {
            Text(title)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            VStack(alignment: .leading, spacing: 5, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct HotkeyRow: View {
    let state: AppState
    let recorder: HotkeyRecorder

    var body: some View {
        HStack(spacing: 8) {
            Text(state.settings.hotkey.display)
                .fontWeight(.medium)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.quaternary, in: .rect(cornerRadius: 5))
            Button(recorder.isRecording ? "Чекаю…" : "Змінити") {
                recorder.isRecording ? recorder.stop() : recorder.start()
            }
        }
        if let problem = recorder.refusal ?? (isTaken ? "Ця комбінація вже зайнята." : nil) {
            Note(problem, isProblem: true)
        } else if recorder.isRecording {
            Note("Натисни нову комбінацію з ⌃, ⌥ або ⌘. Esc скасовує.")
        } else {
            Note("Працює в будь-якій програмі. Вимикає камеру одразу.")
        }
    }

    /// Another app may have taken the combination before this one was started.
    private var isTaken: Bool { state.isHotkeyTaken && !recorder.isRecording }
}

/// The apps whose sound turns the camera on.
private struct AppList: View {
    @Binding var bundleIDs: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(bundleIDs, id: \.self) { bundleID in
                let name = Self.name(of: bundleID)
                HStack(spacing: 6) {
                    Text(name)
                    Button("Прибрати \(name)", systemImage: "minus.circle") {
                        bundleIDs.removeAll { $0 == bundleID }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
            }
            Button("Додати…", action: add)
        }
    }

    /// The bundle id itself if the app is not installed.
    private static func name(of bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.begin { response in
            guard response == .OK else { return }
            for bundleID in panel.urls.compactMap({ Bundle(url: $0)?.bundleIdentifier })
            where !bundleIDs.contains(bundleID) {
                bundleIDs.append(bundleID)
            }
        }
    }
}

private struct TurnSlider: View {
    @Binding var percent: Int

    var body: some View {
        let range = SettingsStore.turnRange
        Slider(
            value: Binding(get: { Double(percent) }, set: { percent = Int($0.rounded()) }),
            in: Double(range.lowerBound)...Double(range.upperBound), step: Double(SettingsStore.turnStep)
        ) {
            Text("Один оберт")
        }
        .labelsHidden()
        Note("міняє гучність на \(percent)%")
            .monospacedDigit()
    }
}

/// A small line under a control.
private struct Note: View {
    let text: String
    let isProblem: Bool

    init(_ text: String, isProblem: Bool = false) {
        self.text = text
        self.isProblem = isProblem
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(isProblem ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            .fixedSize(horizontal: false, vertical: true)
    }
}
