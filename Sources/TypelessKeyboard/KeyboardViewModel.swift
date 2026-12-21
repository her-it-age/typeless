import Combine
import Foundation
import UIKit

@MainActor
final class KeyboardViewModel: ObservableObject {
    @Published var snapshot: SessionSnapshot
    @Published var selectedMode: DictationMode
    @Published var hasFullAccess: Bool = false
    @Published var hasAPIKey: Bool = false
    @Published var selectedTextPreview: String = ""
    @Published var canUndo: Bool = false
    @Published var statusBanner: String?

    var onInsertResult: ((TranscriptionResult) -> Void)?
    var onProvideContext: ((DictationMode) -> PendingCommandContext)?

    private let store: SharedStore
    private let darwinBridge = DarwinNotificationBridge()
    private var pollTimer: Timer?
    private var lastHandledResultID: UUID?

    init(store: SharedStore = .shared) {
        self.store = store
        self.snapshot = store.loadSessionSnapshot()
        self.selectedMode = store.preferredMode
        self.hasAPIKey = store.hasConfiguredAPIKey

        subscribeToDarwinEvents()
    }

    deinit {
        pollTimer?.invalidate()
    }

    var isSessionAlive: Bool {
        snapshot.isBackgroundSessionAlive
    }

    var isRecording: Bool {
        snapshot.phase == .recording
    }

    var isProcessing: Bool {
        snapshot.phase == .processing
    }

    func onAppear(hasFullAccess: Bool) {
        self.hasFullAccess = hasFullAccess
        refreshFromStore()
        consumePendingResultIfNeeded()
        startPolling()
    }

    func onDisappear() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func updateSelectionPreview(_ selectedText: String?) {
        let trimmed = selectedText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        selectedTextPreview = trimmed
    }

    func selectMode(_ mode: DictationMode) {
        selectedMode = mode
        store.preferredMode = mode
    }

    func toggleRecording() {
        guard isSessionAlive else { return }

        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    func startRecording() {
        guard isSessionAlive, !isProcessing else { return }
        statusBanner = nil

        let context = onProvideContext?(selectedMode)
            ?? PendingCommandContext(mode: selectedMode, source: .keyboard)
        store.savePendingContext(context)
        DarwinNotificationBridge.post(AppConstants.DarwinNotification.cmdStartRecording)

        // Optimistic immediate UI feedback
        var optimistic = snapshot
        optimistic.phase = .recording
        optimistic.mode = selectedMode
        optimistic.recordingStartedAt = Date()
        optimistic.errorMessage = nil
        snapshot = optimistic
    }

    func stopRecording() {
        DarwinNotificationBridge.post(AppConstants.DarwinNotification.cmdStopRecording)

        var optimistic = snapshot
        optimistic.phase = .processing
        optimistic.recordingStartedAt = nil
        snapshot = optimistic
    }

    func cancelRecording() {
        DarwinNotificationBridge.post(AppConstants.DarwinNotification.cmdCancelRecording)
    }

    func stopBackgroundSession() {
        DarwinNotificationBridge.post(AppConstants.DarwinNotification.cmdStopSession)
        snapshot = SessionSnapshot(phase: .inactive, mode: selectedMode)
    }

    func refreshFromStore() {
        snapshot = store.loadSessionSnapshot()
        hasAPIKey = store.hasConfiguredAPIKey
    }

    // MARK: - Private

    private func subscribeToDarwinEvents() {
        darwinBridge.observe(AppConstants.DarwinNotification.eventStateChanged) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshFromStore()
            }
        }

        darwinBridge.observe(AppConstants.DarwinNotification.eventResultReady) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshFromStore()
                self?.consumePendingResultIfNeeded()
            }
        }
    }

    private func consumePendingResultIfNeeded() {
        guard let result = store.loadLatestResult(),
              !result.consumedByKeyboard,
              result.source == .keyboard,
              result.id != lastHandledResultID else {
            return
        }

        lastHandledResultID = result.id
        store.markLatestResultConsumed()
        onInsertResult?(result)

        statusBanner = result.replacedSelection ? "선택한 텍스트를 AI로 교체했습니다" : "입력 완료"
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            if self?.statusBanner == "입력 완료" || self?.statusBanner == "선택한 텍스트를 AI로 교체했습니다" {
                self?.statusBanner = nil
            }
        }
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshFromStore()
                self?.consumePendingResultIfNeeded()
            }
        }
    }
}
