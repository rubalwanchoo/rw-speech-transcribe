import AppKit

@MainActor
final class SettingsWindowController: NSWindowController {
    var onToggleRecording: (() -> Void)?
    var onMicrophoneChanged: ((String) -> Void)?
    var onLaunchAtLoginChanged: ((Bool) -> Void)?

    private let statusLabel = NSTextField(labelWithString: AppState.ready.message)
    private let microphonePopup = NSPopUpButton()
    private let toggleButton = NSButton(title: "Start recording", target: nil, action: nil)
    private let launchAtLoginCheckbox = NSButton(
        checkboxWithTitle: "Start automatically when I log in",
        target: nil,
        action: nil
    )
    private let modelLabel = NSTextField(
        labelWithString: "Model: WhisperKit large-v3 turbo (downloads on first use)"
    )
    private var devices: [MicrophoneDevice] = []

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 330),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "rw-speech-transcribe"
        window.center()
        window.isReleasedWhenClosed = false
        super.init(window: window)
        buildContent()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        microphones: [MicrophoneDevice],
        selectedID: String?,
        launchAtLogin: Bool
    ) {
        devices = microphones
        microphonePopup.removeAllItems()
        microphonePopup.addItems(withTitles: microphones.map(\.name))
        if let selectedID,
           let index = microphones.firstIndex(where: { $0.uniqueID == selectedID })
        {
            microphonePopup.selectItem(at: index)
        }
        microphonePopup.isEnabled = !microphones.isEmpty
        launchAtLoginCheckbox.state = launchAtLogin ? .on : .off
    }

    func setState(_ state: AppState) {
        statusLabel.stringValue = state.message
        statusLabel.textColor = {
            if case .error = state { return .systemRed }
            return .labelColor
        }()
        toggleButton.title = state == .recording ? "Stop recording" : "Start recording"
        toggleButton.isEnabled = state.canToggleRecording
        microphonePopup.isEnabled = state == .ready || {
            if case .error = state { return true }
            return false
        }()
    }

    func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private func buildContent() {
        guard let contentView = window?.contentView else { return }

        let title = NSTextField(labelWithString: "rw-speech-transcribe")
        title.font = .systemFont(ofSize: 24, weight: .semibold)
        statusLabel.font = .systemFont(ofSize: 14)
        statusLabel.maximumNumberOfLines = 3
        modelLabel.textColor = .secondaryLabelColor
        modelLabel.maximumNumberOfLines = 2

        let microphoneTitle = NSTextField(labelWithString: "Recording microphone")
        microphoneTitle.font = .systemFont(ofSize: 13, weight: .medium)

        toggleButton.target = self
        toggleButton.action = #selector(toggleRecording)
        toggleButton.bezelStyle = .rounded
        microphonePopup.target = self
        microphonePopup.action = #selector(microphoneChanged)
        launchAtLoginCheckbox.target = self
        launchAtLoginCheckbox.action = #selector(launchAtLoginChanged)

        let shortcutLabel = NSTextField(labelWithString: "Global shortcut: Control-R")
        shortcutLabel.textColor = .secondaryLabelColor

        let stack = NSStackView(views: [
            title,
            statusLabel,
            modelLabel,
            microphoneTitle,
            microphonePopup,
            launchAtLoginCheckbox,
            shortcutLabel,
            toggleButton
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        microphonePopup.widthAnchor.constraint(equalToConstant: 440).isActive = true
        toggleButton.widthAnchor.constraint(equalToConstant: 150).isActive = true

        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 30),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -30),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 28)
        ])
    }

    @objc private func toggleRecording() {
        onToggleRecording?()
    }

    @objc private func microphoneChanged() {
        let index = microphonePopup.indexOfSelectedItem
        guard devices.indices.contains(index) else { return }
        onMicrophoneChanged?(devices[index].uniqueID)
    }

    @objc private func launchAtLoginChanged() {
        onLaunchAtLoginChanged?(launchAtLoginCheckbox.state == .on)
    }
}
