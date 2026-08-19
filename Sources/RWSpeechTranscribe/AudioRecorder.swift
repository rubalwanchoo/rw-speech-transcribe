import AVFoundation
import AudioToolbox
import Foundation

struct MicrophoneDevice: Equatable {
    let uniqueID: String
    let name: String
}

struct RecordedAudio {
    let url: URL
    let peakLevelDB: Float

    var containsAudibleSignal: Bool {
        peakLevelDB > -55
    }
}

final class AudioRecorder: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    private let captureQueue = DispatchQueue(label: "com.rubalwanchoo.rw-speech.capture")
    private let lock = NSLock()
    private var session: AVCaptureSession?
    private var writer: AVAssetWriter?
    private var writerInput: AVAssetWriterInput?
    private var outputURL: URL?
    private var startedWriting = false
    private var peakLevelDB: Float = -160

    private static var captureDevices: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external],
            mediaType: .audio,
            position: .unspecified
        ).devices
    }

    static func microphones() -> [MicrophoneDevice] {
        captureDevices.map {
            MicrophoneDevice(uniqueID: $0.uniqueID, name: $0.localizedName)
        }
    }

    static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        default:
            return false
        }
    }

    func start(deviceID: String?) throws {
        guard session == nil else { throw AudioRecorderError.alreadyRecording }

        let device: AVCaptureDevice
        if let deviceID,
           let selected = Self.captureDevices
            .first(where: { $0.uniqueID == deviceID })
        {
            device = selected
        } else if let defaultDevice = AVCaptureDevice.default(for: .audio) {
            device = defaultDevice
        } else {
            throw AudioRecorderError.noMicrophone
        }

        let session = AVCaptureSession()
        let deviceInput = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(deviceInput) else {
            throw AudioRecorderError.cannotUseMicrophone
        }
        session.addInput(deviceInput)

        let output = AVCaptureAudioDataOutput()
        output.setSampleBufferDelegate(self, queue: captureQueue)
        guard session.canAddOutput(output) else {
            throw AudioRecorderError.cannotUseMicrophone
        }
        session.addOutput(output)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("rw-speech-\(UUID().uuidString)")
            .appendingPathExtension("m4a")
        let writer = try AVAssetWriter(outputURL: url, fileType: .m4a)
        let settings = output.recommendedAudioSettingsForAssetWriter(writingTo: .m4a) ?? [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 96_000
            ]
        let writerInput = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
        writerInput.expectsMediaDataInRealTime = true
        guard writer.canAdd(writerInput) else {
            throw AudioRecorderError.cannotCreateRecording
        }
        writer.add(writerInput)

        lock.withLock {
            self.session = session
            self.writer = writer
            self.writerInput = writerInput
            self.outputURL = url
            self.startedWriting = false
            self.peakLevelDB = -160
        }
        captureQueue.async {
            session.startRunning()
        }
    }

    func stop() async throws -> RecordedAudio {
        let values = lock.withLock {
            (session, writer, writerInput, outputURL, startedWriting, peakLevelDB)
        }
        guard let session = values.0,
              let writer = values.1,
              let writerInput = values.2,
              let outputURL = values.3
        else {
            throw AudioRecorderError.notRecording
        }

        captureQueue.sync {
            session.stopRunning()
        }
        writerInput.markAsFinished()

        guard values.4 else {
            clear()
            try? FileManager.default.removeItem(at: outputURL)
            throw AudioRecorderError.noAudioCaptured
        }

        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }
        defer { clear() }
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: outputURL)
            throw writer.error ?? AudioRecorderError.cannotCreateRecording
        }
        return RecordedAudio(url: outputURL, peakLevelDB: values.5)
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        lock.withLock {
            guard let writer, let writerInput else { return }
            if writer.status == .unknown {
                writer.startWriting()
                writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
                startedWriting = true
            }
            if writer.status == .writing, writerInput.isReadyForMoreMediaData {
                writerInput.append(sampleBuffer)
            }
            for channel in connection.audioChannels {
                peakLevelDB = max(peakLevelDB, channel.peakHoldLevel)
            }
        }
    }

    private func clear() {
        lock.withLock {
            session = nil
            writer = nil
            writerInput = nil
            outputURL = nil
            startedWriting = false
            peakLevelDB = -160
        }
    }
}

enum AudioRecorderError: LocalizedError {
    case alreadyRecording
    case notRecording
    case noMicrophone
    case cannotUseMicrophone
    case cannotCreateRecording
    case noAudioCaptured

    var errorDescription: String? {
        switch self {
        case .alreadyRecording:
            return "Recording is already active."
        case .notRecording:
            return "Recording is not active."
        case .noMicrophone:
            return "No microphone is available."
        case .cannotUseMicrophone:
            return "The selected microphone could not be opened."
        case .cannotCreateRecording:
            return "The audio recording file could not be created."
        case .noAudioCaptured:
            return "No microphone audio was captured."
        }
    }
}
