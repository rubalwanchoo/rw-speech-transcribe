import Foundation
import WhisperKit

actor TranscriptionService {
    static let modelName = "large-v3-v20240930_626MB"

    private var whisperKit: WhisperKit?

    var isLoaded: Bool {
        whisperKit != nil
    }

    func transcribe(audioURL: URL) async throws -> String {
        let pipe: WhisperKit
        if let whisperKit {
            pipe = whisperKit
        } else {
            pipe = try await WhisperKit(
                WhisperKitConfig(model: Self.modelName)
            )
            whisperKit = pipe
        }

        let results = try await pipe.transcribe(audioPath: audioURL.path)
        let text = results.map(\.text)
            .joined(separator: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw TranscriptionError.noSpeech
        }
        return text
    }
}

enum TranscriptionError: LocalizedError {
    case noSpeech
    case silence

    var errorDescription: String? {
        switch self {
        case .noSpeech:
            return "No speech could be transcribed."
        case .silence:
            return "No audible microphone signal was detected."
        }
    }
}
