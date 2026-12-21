import Combine
import Foundation
import UIKit

@MainActor
public final class DictationCoordinator: ObservableObject {
    @Published public var snapshot: SessionSnapshot
    @Published public var settings: AppSettings
    @Published public var dictionaryEntries: [DictionaryEntry]
    @Published public var latestResult: TranscriptionResult?
    @Published public var liveAudioLevel: Float = 0
    @Published public var showReturnToAppBanner: Bool = false
    @Published public var apiKeyConfigured: Bool = false
    @Published public var openSettingsTabRequestCount: Int = 0

    private let store: SharedStore
    private let audioManager: AudioSessionManager
    private let liveActivityManager: LiveActivityManager
    private let geminiClient: GeminiClient
    private let darwinBridge = DarwinNotificationBridge()

    private var heartbeatTimer: Timer?
    private var idleSleepTimer: Timer?
    private var processingTask: Task<Void, Never>?
    private var activeContext: PendingCommandContext?

    public init(
        store: SharedStore = .shared,
        audioManager: AudioSessionManager = AudioSessionManager(),
        liveActivityManager: LiveActivityManager = LiveActivityManager(),
        geminiClient: GeminiClient = GeminiClient()
    ) {
        self.store = store
        self.audioManager = audioManager
        self.liveActivityManager = liveActivityManager
        self.geminiClient = geminiClient

        self.settings = store.loadSettings()
        self.dictionaryEntries = store.loadDictionary()
        self.latestResult = store.loadLatestResult()
        self.snapshot = SessionSnapshot(phase: .inactive, mode: store.preferredMode)
        self.apiKeyConfigured = !APIKeyStore.loadAPIKey().isEmpty
        store.hasConfiguredAPIKey = self.apiKeyConfigured

        // Reset stale state on cold launch
        publishSnapshot(self.snapshot)

        wireAudioCallbacks()
        wireKeyboardDarwinCommands()
    }

    // MARK: - URL Scheme Entry (Called from Keyboard Extension)

    public func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == AppConstants.urlScheme else { return }

        let host = url.host?.lowercased() ?? ""
        switch host {
        case "start-session":
            Task {
                let started = await startBackgroundSession()
                if started {
                    showReturnToAppBanner = true
                }
            }
        case "record":
            Task {
                let started = await startBackgroundSession()
                if started {
                    let context = store.loadPendingContext()
                        ?? PendingCommandContext(mode: store.preferredMode, source: .keyboard)
                    startRecording(context: context)
                }
            }
        case "stop-session":
            stopBackgroundSession()
        case "settings":
            openSettingsTabRequestCount += 1
        default:
            break
        }
    }

    // MARK: - Background Session Control

    @discardableResult
    public func startBackgroundSession() async -> Bool {
        do {
            try await audioManager.startBackgroundSession()
            let now = Date()
            var next = snapshot
            next.phase = .standby
            next.sessionStartedAt = now
            next.recordingStartedAt = nil
            next.errorMessage = nil
            next.heartbeatAt = now
            publishSnapshot(next)

            startHeartbeatTimer()
            resetIdleSleepTimer()

            liveActivityManager.startOrUpdate(
                phase: .standby,
                mode: next.mode,
                statusMessage: "키보드에서 바로 녹음 가능",
                lastPreview: latestResult?.text ?? ""
            )
            return true
        } catch {
            reportError(error.localizedDescription)
            return false
        }
    }

    public func stopBackgroundSession() {
        processingTask?.cancel()
        audioManager.stopSession()
        stopTimers()
        liveActivityManager.endAll()
        showReturnToAppBanner = false
        liveAudioLevel = 0

        let next = SessionSnapshot(
            phase: .inactive,
            mode: snapshot.mode,
            sessionStartedAt: nil,
            recordingStartedAt: nil,
            audioLevel: 0,
            errorMessage: nil,
            heartbeatAt: .distantPast
        )
        publishSnapshot(next)
    }

    // MARK: - Dictation / Voice Command Control

    public func toggleInAppRecording(mode: DictationMode, selectedText: String? = nil) {
        if snapshot.phase == .recording {
            stopRecordingAndProcess()
        } else {
            Task {
                if !audioManager.isSessionRunning {
                    let ok = await startBackgroundSession()
                    guard ok else { return }
                }
                let context = PendingCommandContext(
                    mode: mode,
                    selectedText: selectedText,
                    source: .mainApp
                )
                startRecording(context: context)
            }
        }
    }

    public func startRecording(context: PendingCommandContext) {
        guard audioManager.isSessionRunning else {
            reportError("백그라운드 음성 세션이 꺼져 있습니다. 먼저 세션을 시작해 주세요.")
            return
        }

        // Refresh latest settings & dictionary before recording
        settings = store.loadSettings()
        dictionaryEntries = store.loadDictionary()
        activeContext = context
        store.preferredMode = context.mode

        do {
            try audioManager.beginCapture()
            idleSleepTimer?.invalidate()

            let now = Date()
            var next = snapshot
            next.phase = .recording
            next.mode = context.mode
            next.recordingStartedAt = now
            next.errorMessage = nil
            next.heartbeatAt = now
            publishSnapshot(next)

            triggerHaptic(.medium)

            liveActivityManager.startOrUpdate(
                phase: .recording,
                mode: context.mode,
                recordingStartedAt: now,
                statusMessage: context.mode == .command ? "음성 명령 듣는 중..." : "받아쓰기 녹음 중..."
            )
        } catch {
            reportError(error.localizedDescription)
        }
    }

    public func cancelRecording() {
        audioManager.cancelCapture()
        activeContext = nil
        liveAudioLevel = 0

        guard audioManager.isSessionRunning else { return }

        var next = snapshot
        next.phase = .standby
        next.recordingStartedAt = nil
        next.audioLevel = 0
        next.errorMessage = nil
        next.heartbeatAt = Date()
        publishSnapshot(next)
        resetIdleSleepTimer()

        liveActivityManager.startOrUpdate(
            phase: .standby,
            mode: next.mode,
            statusMessage: "녹음 취소됨 · 바로 녹음 가능"
        )
    }

    public func stopRecordingAndProcess() {
        guard snapshot.phase == .recording else { return }

        let context = activeContext
            ?? store.loadPendingContext()
            ?? PendingCommandContext(mode: snapshot.mode, source: .keyboard)
        activeContext = nil

        let clip: RecordedAudioClip
        do {
            clip = try audioManager.finishCapture()
        } catch {
            liveAudioLevel = 0
            reportError(error.localizedDescription, keepSessionAlive: true)
            return
        }

        liveAudioLevel = 0

        var processingState = snapshot
        processingState.phase = .processing
        processingState.mode = context.mode
        processingState.recordingStartedAt = nil
        processingState.audioLevel = 0
        processingState.errorMessage = nil
        processingState.heartbeatAt = Date()
        publishSnapshot(processingState)

        liveActivityManager.startOrUpdate(
            phase: .processing,
            mode: context.mode,
            statusMessage: "Gemini AI가 문장을 다듬는 중..."
        )

        let apiKey = APIKeyStore.loadAPIKey()
        let currentSettings = store.loadSettings()
        let dictionary = store.loadDictionary()
        let prompt = PromptBuilder.build(
            mode: context.mode,
            dictionary: dictionary,
            context: context,
            languageHint: currentSettings.languageHint
        )

        processingTask?.cancel()
        processingTask = Task { [weak self] in
            guard let self else { return }
            do {
                let outputText = try await self.geminiClient.processAudio(
                    audioData: clip.data,
                    mimeType: clip.mimeType,
                    apiKey: apiKey,
                    modelID: currentSettings.effectiveModelID,
                    prompt: prompt
                )

                let replacedSelection = context.mode == .command
                    && !(context.selectedText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

                let result = TranscriptionResult(
                    requestID: context.requestID,
                    mode: context.mode,
                    text: outputText,
                    replacedSelection: replacedSelection,
                    source: context.source,
                    consumedByKeyboard: context.source == .mainApp
                )

                self.latestResult = result
                self.store.saveLatestResult(result)
                self.store.savePendingContext(nil)

                var doneState = self.snapshot
                doneState.phase = self.audioManager.isSessionRunning ? .standby : .completed
                doneState.errorMessage = nil
                doneState.heartbeatAt = Date()
                self.publishSnapshot(doneState)

                DarwinNotificationBridge.post(AppConstants.DarwinNotification.eventResultReady)
                self.triggerHaptic(.light)

                if self.audioManager.isSessionRunning {
                    self.resetIdleSleepTimer()
                    self.liveActivityManager.startOrUpdate(
                        phase: .standby,
                        mode: context.mode,
                        statusMessage: "완료 · 바로 다시 녹음 가능",
                        lastPreview: outputText
                    )
                }
            } catch is CancellationError {
                return
            } catch {
                self.reportError(error.localizedDescription, keepSessionAlive: true)
            }
        }
    }

    // MARK: - Settings & Dictionary Persistence

    public func updateSettings(_ newSettings: AppSettings) {
        settings = newSettings
        store.saveSettings(newSettings)
        if audioManager.isSessionRunning && snapshot.phase == .standby {
            resetIdleSleepTimer()
        }
    }

    public func addDictionaryEntry(term: String, pronunciationHint: String, note: String) {
        let cleanTerm = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTerm.isEmpty else { return }
        let entry = DictionaryEntry(
            term: cleanTerm,
            pronunciationHint: pronunciationHint.trimmingCharacters(in: .whitespacesAndNewlines),
            note: note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        dictionaryEntries.insert(entry, at: 0)
        store.saveDictionary(dictionaryEntries)
    }

    public func updateDictionaryEntry(_ entry: DictionaryEntry) {
        guard let index = dictionaryEntries.firstIndex(where: { $0.id == entry.id }) else { return }
        dictionaryEntries[index] = entry
        store.saveDictionary(dictionaryEntries)
    }

    public func deleteDictionaryEntries(at offsets: IndexSet) {
        dictionaryEntries.remove(atOffsets: offsets)
        store.saveDictionary(dictionaryEntries)
    }

    public func saveAPIKey(_ key: String) throws {
        try APIKeyStore.saveAPIKey(key)
        apiKeyConfigured = !APIKeyStore.loadAPIKey().isEmpty
    }

    public func testGeminiConnection(apiKey: String, modelID: String) async throws -> String {
        try await geminiClient.testConnection(apiKey: apiKey, modelID: modelID)
    }

    // MARK: - Wiring & Timers

    private func wireAudioCallbacks() {
        audioManager.onAudioLevel = { [weak self] level in
            Task { @MainActor [weak self] in
                guard let self, self.snapshot.phase == .recording else { return }
                self.liveAudioLevel = level
                var updated = self.snapshot
                updated.audioLevel = level
                updated.heartbeatAt = Date()
                self.store.saveSessionSnapshot(updated)
            }
        }

        audioManager.onSessionInterrupted = { [weak self] reason in
            Task { @MainActor [weak self] in
                self?.reportError(reason, keepSessionAlive: true)
            }
        }
    }

    private func wireKeyboardDarwinCommands() {
        darwinBridge.observe(AppConstants.DarwinNotification.cmdStartRecording) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let context = self.store.loadPendingContext()
                    ?? PendingCommandContext(mode: self.store.preferredMode, source: .keyboard)
                self.startRecording(context: context)
            }
        }

        darwinBridge.observe(AppConstants.DarwinNotification.cmdStopRecording) { [weak self] in
            Task { @MainActor [weak self] in
                self?.stopRecordingAndProcess()
            }
        }

        darwinBridge.observe(AppConstants.DarwinNotification.cmdCancelRecording) { [weak self] in
            Task { @MainActor [weak self] in
                self?.cancelRecording()
            }
        }

        darwinBridge.observe(AppConstants.DarwinNotification.cmdStopSession) { [weak self] in
            Task { @MainActor [weak self] in
                self?.stopBackgroundSession()
            }
        }
    }

    private func startHeartbeatTimer() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(
            withTimeInterval: AppConstants.heartbeatIntervalSeconds,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.audioManager.isSessionRunning else { return }
                var next = self.snapshot
                next.heartbeatAt = Date()
                self.snapshot = next
                self.store.saveSessionSnapshot(next)
            }
        }
    }

    private func resetIdleSleepTimer() {
        idleSleepTimer?.invalidate()
        let minutes = max(settings.autoSleepMinutes, 1)
        idleSleepTimer = Timer.scheduledTimer(
            withTimeInterval: TimeInterval(minutes * 60),
            repeats: false
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.snapshot.phase == .standby else { return }
                self.stopBackgroundSession()
            }
        }
    }

    private func stopTimers() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        idleSleepTimer?.invalidate()
        idleSleepTimer = nil
    }

    private func reportError(_ message: String, keepSessionAlive: Bool = false) {
        var next = snapshot
        next.phase = keepSessionAlive && audioManager.isSessionRunning ? .error : .inactive
        next.recordingStartedAt = nil
        next.audioLevel = 0
        next.errorMessage = message
        next.heartbeatAt = audioManager.isSessionRunning ? Date() : .distantPast
        publishSnapshot(next)

        if audioManager.isSessionRunning {
            liveActivityManager.startOrUpdate(
                phase: .error,
                mode: next.mode,
                statusMessage: String(message.prefix(60))
            )
            resetIdleSleepTimer()
        }
    }

    private func publishSnapshot(_ snapshot: SessionSnapshot) {
        self.snapshot = snapshot
        store.saveSessionSnapshot(snapshot)
        DarwinNotificationBridge.post(AppConstants.DarwinNotification.eventStateChanged)
    }

    private func triggerHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard settings.hapticsEnabled else { return }
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.impactOccurred()
    }
}
