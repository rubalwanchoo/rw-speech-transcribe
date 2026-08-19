import AppKit
import AVFoundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let defaults = UserDefaults.standard
    private let recorder = AudioRecorder()
    private let transcriptionService = TranscriptionService()
    private let settingsWindow = SettingsWindowController()
    private var stateMachine = RecordingStateMachine()
    private var hotKey: HotKeyManager?
    private var statusItem: NSStatusItem!
    private var recordMenuItem: NSMenuItem!
    private var statusMenuItem: NSMenuItem!
    private var selectedMicrophoneID: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        configureStatusItem()
        configureSettings()
        configureHotKey()
        configureLoginItem()
        updateUI()

        if !defaults.bool(forKey: "hasCompletedFirstLaunch") {
            defaults.set(true, forKey: "hasCompletedFirstLaunch")
            settingsWindow.show()
        }
        Task {
            if !(await AudioRecorder.requestPermission()) {
                stateMachine.fail(
                    "Microphone access is denied. Enable rw-speech-transcribe in "
                        + "System Settings → Privacy & Security → Microphone."
                )
                updateUI()
            }
        }
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        settingsWindow.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey?.unregister()
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "waveform.circle.fill", accessibilityDescription: nil)
            let configuration = NSImage.SymbolConfiguration(
                paletteColors: [.systemOrange, .white]
            )
            button.image = image?.withSymbolConfiguration(configuration)
            button.image?.isTemplate = false
            button.toolTip = "rw-speech-transcribe"
        }

        let menu = NSMenu()
        statusMenuItem = NSMenuItem(title: AppState.ready.message, action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)
        menu.addItem(.separator())

        recordMenuItem = NSMenuItem(
            title: "Start recording",
            action: #selector(toggleRecording),
            keyEquivalent: ""
        )
        recordMenuItem.target = self
        menu.addItem(recordMenuItem)

        let settingsItem = NSMenuItem(
            title: "Open settings",
            action: #selector(showSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit rw-speech-transcribe",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
        statusItem.menu = menu
    }

    private func configureSettings() {
        let microphones = AudioRecorder.microphones()
        let savedID = defaults.string(forKey: "microphoneID")
        let hasConfiguredMicrophone = defaults.bool(forKey: "microphoneSelectionConfigured")
        let validSavedID = hasConfiguredMicrophone
            && microphones.contains(where: { $0.uniqueID == savedID })
            ? savedID
            : nil
        let preferredUSB = microphones.first {
            $0.name.localizedCaseInsensitiveContains("USB microphone")
        }?.uniqueID
        selectedMicrophoneID = validSavedID
            ?? preferredUSB
            ?? AVCaptureDevice.default(for: .audio)?.uniqueID
            ?? microphones.first?.uniqueID
        if let selectedMicrophoneID {
            defaults.set(selectedMicrophoneID, forKey: "microphoneID")
            defaults.set(true, forKey: "microphoneSelectionConfigured")
        }

        settingsWindow.configure(
            microphones: microphones,
            selectedID: selectedMicrophoneID,
            launchAtLogin: LoginItemManager.isEnabled
        )
        settingsWindow.onToggleRecording = { [weak self] in
            self?.toggleRecording()
        }
        settingsWindow.onMicrophoneChanged = { [weak self] deviceID in
            self?.selectedMicrophoneID = deviceID
            self?.defaults.set(deviceID, forKey: "microphoneID")
            self?.defaults.set(true, forKey: "microphoneSelectionConfigured")
        }
        settingsWindow.onLaunchAtLoginChanged = { [weak self] enabled in
            do {
                try LoginItemManager.setEnabled(enabled)
            } catch {
                self?.showError("Could not update launch at login: \(error.localizedDescription)")
            }
        }
    }

    private func configureHotKey() {
        let hotKey = HotKeyManager { [weak self] in
            self?.toggleRecording()
        }
        do {
            try hotKey.register()
            self.hotKey = hotKey
        } catch {
            stateMachine.fail(error.localizedDescription)
            showError(error.localizedDescription)
        }
    }

    private func configureLoginItem() {
        guard !defaults.bool(forKey: "loginItemConfigured") else { return }
        do {
            try LoginItemManager.setEnabled(true)
            defaults.set(true, forKey: "loginItemConfigured")
        } catch {
            showError("Launch at login could not be enabled: \(error.localizedDescription)")
        }
    }

    @objc private func toggleRecording() {
        switch stateMachine.state {
        case .ready:
            startRecording()
        case .recording:
            stopRecording()
        case .error:
            stateMachine.recover()
            updateUI()
            startRecording()
        case .loadingModel, .transcribing:
            NSSound.beep()
        }
    }

    private func startRecording() {
        Task {
            guard await AudioRecorder.requestPermission() else {
                stateMachine.fail(
                    "Microphone access is denied. Enable it in System Settings → "
                        + "Privacy & Security → Microphone."
                )
                updateUI()
                showError(stateMachine.state.message)
                return
            }
            do {
                try recorder.start(deviceID: selectedMicrophoneID)
                try stateMachine.startRecording()
                updateUI()
                NSSound(named: "Tink")?.play()
            } catch {
                stateMachine.fail(error.localizedDescription)
                updateUI()
                showError(error.localizedDescription)
            }
        }
    }

    private func stopRecording() {
        do {
            try stateMachine.stopRecording()
            updateUI()
        } catch {
            stateMachine.fail(error.localizedDescription)
            updateUI()
            return
        }

        Task {
            do {
                let recording = try await recorder.stop()
                guard recording.containsAudibleSignal else {
                    try? FileManager.default.removeItem(at: recording.url)
                    throw TranscriptionError.silence
                }
                if !(await transcriptionService.isLoaded) {
                    stateMachine.loadingModel()
                    updateUI()
                }
                defer {
                    try? FileManager.default.removeItem(at: recording.url)
                }
                let text = try await transcriptionService.transcribe(audioURL: recording.url)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                stateMachine.finish()
                updateUI()
                NSSound(named: "Glass")?.play()
                showSuccess("\(text.count) characters copied — paste with Command-V")
            } catch {
                stateMachine.fail(error.localizedDescription)
                updateUI()
                showError(error.localizedDescription)
            }
        }
    }

    private func updateUI() {
        let state = stateMachine.state
        settingsWindow.setState(state)
        statusMenuItem.title = state.message
        recordMenuItem.title = state == .recording ? "Stop recording" : "Start recording"
        recordMenuItem.isEnabled = state.canToggleRecording
        statusItem.button?.toolTip = "rw-speech-transcribe: \(state.message)"
    }

    @objc private func showSettings() {
        settingsWindow.show()
    }

    private func showError(_ message: String) {
        showAlert(title: "rw-speech-transcribe", message: message, style: .critical)
    }

    private func showSuccess(_ message: String) {
        statusMenuItem.title = message
        statusItem.button?.toolTip = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            self?.updateUI()
        }
    }

    private func showAlert(
        title: String,
        message: String,
        style: NSAlert.Style = .informational
    ) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = style
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}
