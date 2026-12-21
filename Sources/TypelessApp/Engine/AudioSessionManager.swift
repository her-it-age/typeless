import AVFoundation
import Foundation

public struct RecordedAudioClip {
    public let data: Data
    public let mimeType: String
    public let durationSeconds: TimeInterval
}

public enum AudioSessionError: LocalizedError {
    case permissionDenied
    case engineUnavailable
    case recordingTooShort
    case failedToReadRecording

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "마이크 권한이 거부되어 있습니다. iOS 설정 > Typeless에서 마이크를 허용해 주세요."
        case .engineUnavailable:
            return "오디오 세션을 시작할 수 없습니다. 다른 앱에서 마이크를 사용 중인지 확인해 주세요."
        case .recordingTooShort:
            return "녹음이 너무 짧습니다. 최소 0.4초 이상 말씀해 주세요."
        case .failedToReadRecording:
            return "녹음 파일을 읽는 데 실패했습니다."
        }
    }
}

/// Manages a persistent AVAudioEngine session so the container app stays alive in the background
/// (anchored by a Live Activity) and can capture audio instantly when signaled by the Keyboard Extension.
public final class AudioSessionManager {
    private let audioEngine = AVAudioEngine()
    private var silentNode: AVAudioSourceNode?

    private let writeQueue = DispatchQueue(label: "com.personal.typeless.audio.write")
    private var isCapturing = false
    private var currentAudioFile: AVAudioFile?
    private var currentFileURL: URL?
    private var currentMimeType: String = "audio/mp4"
    private var captureStartedAt: Date?

    private var lastLevelReportTime: TimeInterval = 0
    private var routeChangeObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?

    public private(set) var isSessionRunning = false
    public var onAudioLevel: ((Float) -> Void)?
    public var onSessionInterrupted: ((String) -> Void)?

    public init() {
        registerAudioNotifications()
    }

    deinit {
        if let routeChangeObserver {
            NotificationCenter.default.removeObserver(routeChangeObserver)
        }
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        stopSession()
    }

    public static func currentPermissionStatus() -> AVAudioApplication.recordPermission {
        AVAudioApplication.shared.recordPermission
    }

    public static func requestMicrophonePermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    // MARK: - Background Session Lifecycle

    public func startBackgroundSession() async throws {
        let granted = await Self.requestMicrophonePermission()
        guard granted else {
            throw AudioSessionError.permissionDenied
        }

        if isSessionRunning && audioEngine.isRunning {
            return
        }

        try configureAndStartEngine()
    }

    public func stopSession() {
        writeQueue.sync {
            isCapturing = false
            currentAudioFile = nil
        }

        audioEngine.inputNode.removeTap(onBus: 0)
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if let silentNode {
            audioEngine.detach(silentNode)
            self.silentNode = nil
        }
        audioEngine.reset()

        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        isSessionRunning = false
    }

    // MARK: - Capture Control

    public func beginCapture() throws {
        guard isSessionRunning else {
            throw AudioSessionError.engineUnavailable
        }

        if !audioEngine.isRunning {
            try configureAndStartEngine()
        }

        let baseURL = SharedStore.shared.sharedRecordingFileURL
        let wavFallbackURL = baseURL.deletingPathExtension().appendingPathExtension("wav")
        try? FileManager.default.removeItem(at: baseURL)
        try? FileManager.default.removeItem(at: wavFallbackURL)

        writeQueue.sync {
            currentAudioFile = nil
            currentFileURL = baseURL
            currentMimeType = "audio/mp4"
            captureStartedAt = Date()
            isCapturing = true
        }
    }

    public func cancelCapture() {
        writeQueue.sync {
            isCapturing = false
            currentAudioFile = nil
            if let url = currentFileURL {
                try? FileManager.default.removeItem(at: url)
            }
            currentFileURL = nil
            captureStartedAt = nil
        }
    }

    public func finishCapture() throws -> RecordedAudioClip {
        var fileURL: URL?
        var mimeType = "audio/mp4"
        var duration: TimeInterval = 0

        writeQueue.sync {
            isCapturing = false
            // Closing the reference flushes the audio file header cleanly.
            currentAudioFile = nil
            fileURL = currentFileURL
            mimeType = currentMimeType
            if let started = captureStartedAt {
                duration = Date().timeIntervalSince(started)
            }
            captureStartedAt = nil
        }

        guard duration >= 0.35 else {
            if let fileURL {
                try? FileManager.default.removeItem(at: fileURL)
            }
            throw AudioSessionError.recordingTooShort
        }

        guard let fileURL,
              let data = try? Data(contentsOf: fileURL),
              !data.isEmpty else {
            throw AudioSessionError.failedToReadRecording
        }

        try? FileManager.default.removeItem(at: fileURL)
        return RecordedAudioClip(data: data, mimeType: mimeType, durationSeconds: duration)
    }

    // MARK: - Engine Setup

    private func configureAndStartEngine() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers]
        )
        try session.setActive(true)

        audioEngine.inputNode.removeTap(onBus: 0)
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if let silentNode {
            audioEngine.detach(silentNode)
            self.silentNode = nil
        }
        audioEngine.reset()

        // Silent source keeps the audio graph active in background without interrupting user media.
        let mainMixer = audioEngine.mainMixerNode
        let outputFormat = mainMixer.outputFormat(forBus: 0)
        let silence = AVAudioSourceNode(format: outputFormat) { _, _, _, audioBufferList -> OSStatus in
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for buffer in ablPointer {
                if let mData = buffer.mData {
                    memset(mData, 0, Int(buffer.mDataByteSize))
                }
            }
            return noErr
        }
        audioEngine.attach(silence)
        audioEngine.connect(silence, to: mainMixer, format: outputFormat)
        mainMixer.outputVolume = 0.0
        self.silentNode = silence

        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw AudioSessionError.engineUnavailable
        }

        inputNode.installTap(onBus: 0, bufferSize: 2048, format: nil) { [weak self] buffer, _ in
            self?.handleInputBuffer(buffer)
        }

        audioEngine.prepare()
        try audioEngine.start()
        isSessionRunning = true
    }

    private func handleInputBuffer(_ buffer: AVAudioPCMBuffer) {
        let level = computeNormalizedRMS(buffer: buffer)
        let now = CFAbsoluteTimeGetCurrent()

        writeQueue.async { [weak self] in
            guard let self, self.isCapturing else { return }

            if self.currentAudioFile == nil {
                self.createAudioFileIfNeeded(matching: buffer.format)
            }

            if let file = self.currentAudioFile {
                try? file.write(from: buffer)
            }

            if now - self.lastLevelReportTime >= 0.08 {
                self.lastLevelReportTime = now
                DispatchQueue.main.async {
                    self.onAudioLevel?(level)
                }
            }
        }
    }

    private func createAudioFileIfNeeded(matching format: AVAudioFormat) {
        guard let targetURL = currentFileURL else { return }

        // Primary: compact AAC (.m4a) for ultra-fast Gemini API upload
        let aacSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: Int(format.channelCount),
            AVEncoderBitRateKey: 32_000,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
        ]

        if let aacFile = try? AVAudioFile(
            forWriting: targetURL,
            settings: aacSettings,
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        ) {
            currentAudioFile = aacFile
            currentMimeType = "audio/mp4"
            return
        }

        // Fallback: uncompressed WAV (handles unusual Bluetooth HFP sample rates safely)
        let wavURL = targetURL.deletingPathExtension().appendingPathExtension("wav")
        let pcmSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: Int(format.channelCount),
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]

        if let wavFile = try? AVAudioFile(
            forWriting: wavURL,
            settings: pcmSettings,
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        ) {
            currentFileURL = wavURL
            currentAudioFile = wavFile
            currentMimeType = "audio/wav"
        }
    }

    private func computeNormalizedRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0 }

        var sum: Float = 0
        for index in 0..<frameLength {
            let sample = channelData[index]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(frameLength))
        let decibels = 20 * log10(max(rms, 0.0001))
        let normalized = (decibels + 50) / 50
        return min(max(normalized, 0), 1)
    }

    // MARK: - System Interruptions

    private func registerAudioNotifications() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let userInfo = notification.userInfo,
                  let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
                return
            }

            switch type {
            case .began:
                self.cancelCapture()
                self.onSessionInterrupted?("전화 또는 다른 앱의 오디오로 인해 세션이 일시 중단되었습니다.")
            case .ended:
                if self.isSessionRunning {
                    try? self.configureAndStartEngine()
                }
            @unknown default:
                break
            }
        }

        routeChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  self.isSessionRunning,
                  let userInfo = notification.userInfo,
                  let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else {
                return
            }

            if reason == .newDeviceAvailable || reason == .oldDeviceUnavailable {
                // Re-bind engine cleanly when AirPods or headsets connect/disconnect.
                if !self.isCapturing {
                    try? self.configureAndStartEngine()
                }
            }
        }
    }
}
