import Foundation

enum AppState: Equatable {
    case ready
    case recording
    case loadingModel
    case transcribing
    case error(String)

    var message: String {
        switch self {
        case .ready:
            return "Ready — press Control-R to record"
        case .recording:
            return "Recording — press Control-R to stop"
        case .loadingModel:
            return "Loading Whisper model…"
        case .transcribing:
            return "Transcribing…"
        case let .error(message):
            return message
        }
    }

    var canToggleRecording: Bool {
        switch self {
        case .ready, .recording, .error:
            return true
        case .loadingModel, .transcribing:
            return false
        }
    }
}

struct RecordingStateMachine {
    private(set) var state: AppState = .ready

    mutating func startRecording() throws {
        guard state == .ready else { throw StateError.invalidTransition }
        state = .recording
    }

    mutating func stopRecording() throws {
        guard state == .recording else { throw StateError.invalidTransition }
        state = .transcribing
    }

    mutating func loadingModel() {
        state = .loadingModel
    }

    mutating func finish() {
        state = .ready
    }

    mutating func fail(_ message: String) {
        state = .error(message)
    }

    mutating func recover() {
        state = .ready
    }
}

enum StateError: LocalizedError {
    case invalidTransition

    var errorDescription: String? {
        "The requested recording action is not valid right now."
    }
}
