import Foundation

public enum DictationMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case dictation
    case command

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dictation:
            return "받아쓰기"
        case .command:
            return "음성 명령"
        }
    }

    public var shortLabel: String {
        switch self {
        case .dictation:
            return "받아쓰기"
        case .command:
            return "AI 명령"
        }
    }

    public var iconName: String {
        switch self {
        case .dictation:
            return "waveform"
        case .command:
            return "sparkles"
        }
    }

    public var helperDescription: String {
        switch self {
        case .dictation:
            return "말버릇(음, 어)과 말실수를 정리해 자연스러운 문장으로 입력합니다."
        case .command:
            return "이메일·메시지를 대신 쓰거나, 선택한 글을 음성 지시로 다듬습니다."
        }
    }
}

public enum RequestSource: String, Codable, Equatable {
    case keyboard
    case mainApp
}

public enum SessionPhase: String, Codable, Equatable, Hashable {
    case inactive
    case standby
    case recording
    case processing
    case completed
    case error

    public var statusText: String {
        switch self {
        case .inactive:
            return "대기 꺼짐"
        case .standby:
            return "바로 녹음 가능"
        case .recording:
            return "듣는 중..."
        case .processing:
            return "Gemini 정리 중..."
        case .completed:
            return "입력 완료"
        case .error:
            return "오류 발생"
        }
    }
}

public struct DictionaryEntry: Codable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var term: String
    public var pronunciationHint: String
    public var note: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        term: String,
        pronunciationHint: String = "",
        note: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.term = term
        self.pronunciationHint = pronunciationHint
        self.note = note
        self.createdAt = createdAt
    }
}

public struct SessionSnapshot: Codable, Equatable {
    public var phase: SessionPhase
    public var mode: DictationMode
    public var sessionStartedAt: Date?
    public var recordingStartedAt: Date?
    public var audioLevel: Float
    public var errorMessage: String?
    public var heartbeatAt: Date

    public init(
        phase: SessionPhase = .inactive,
        mode: DictationMode = .dictation,
        sessionStartedAt: Date? = nil,
        recordingStartedAt: Date? = nil,
        audioLevel: Float = 0,
        errorMessage: String? = nil,
        heartbeatAt: Date = .distantPast
    ) {
        self.phase = phase
        self.mode = mode
        self.sessionStartedAt = sessionStartedAt
        self.recordingStartedAt = recordingStartedAt
        self.audioLevel = audioLevel
        self.errorMessage = errorMessage
        self.heartbeatAt = heartbeatAt
    }

    public var isBackgroundSessionAlive: Bool {
        guard phase != .inactive else { return false }
        return Date().timeIntervalSince(heartbeatAt) <= AppConstants.sessionStaleThresholdSeconds
    }
}

public struct PendingCommandContext: Codable, Equatable {
    public var requestID: UUID
    public var mode: DictationMode
    public var selectedText: String?
    public var textBeforeCursor: String?
    public var textAfterCursor: String?
    public var source: RequestSource
    public var createdAt: Date

    public init(
        requestID: UUID = UUID(),
        mode: DictationMode = .dictation,
        selectedText: String? = nil,
        textBeforeCursor: String? = nil,
        textAfterCursor: String? = nil,
        source: RequestSource = .keyboard,
        createdAt: Date = Date()
    ) {
        self.requestID = requestID
        self.mode = mode
        self.selectedText = selectedText
        self.textBeforeCursor = textBeforeCursor
        self.textAfterCursor = textAfterCursor
        self.source = source
        self.createdAt = createdAt
    }
}

public struct TranscriptionResult: Codable, Identifiable, Equatable {
    public var id: UUID
    public var requestID: UUID
    public var mode: DictationMode
    public var text: String
    public var replacedSelection: Bool
    public var source: RequestSource
    public var createdAt: Date
    public var consumedByKeyboard: Bool

    public init(
        id: UUID = UUID(),
        requestID: UUID,
        mode: DictationMode,
        text: String,
        replacedSelection: Bool = false,
        source: RequestSource,
        createdAt: Date = Date(),
        consumedByKeyboard: Bool = false
    ) {
        self.id = id
        self.requestID = requestID
        self.mode = mode
        self.text = text
        self.replacedSelection = replacedSelection
        self.source = source
        self.createdAt = createdAt
        self.consumedByKeyboard = consumedByKeyboard
    }
}

public struct GeminiModelPreset: Identifiable, Hashable {
    public let id: String
    public let title: String
    public let subtitle: String

    public static let presets: [GeminiModelPreset] = [
        GeminiModelPreset(
            id: "gemini-2.5-flash",
            title: "Gemini 2.5 Flash (추천)",
            subtitle: "음성 이해·한영 혼용·문장 다듬기 균형 최적"
        ),
        GeminiModelPreset(
            id: "gemini-2.5-flash-lite",
            title: "Gemini 2.5 Flash-Lite",
            subtitle: "가장 빠르고 저렴한 초저지연 모델"
        ),
        GeminiModelPreset(
            id: "gemini-2.0-flash",
            title: "Gemini 2.0 Flash",
            subtitle: "안정적인 멀티모달 Flash 모델"
        ),
        GeminiModelPreset(
            id: "custom",
            title: "직접 입력 (최신 모델명)",
            subtitle: "예: gemini-3.7-flash 등 원하는 모델 ID 입력"
        )
    ]
}

public struct AppSettings: Codable, Equatable {
    public var selectedModelPreset: String
    public var customModelID: String
    public var languageHint: String
    public var autoSleepMinutes: Int
    public var hapticsEnabled: Bool
    public var appendSpaceAfterInsert: Bool

    public init(
        selectedModelPreset: String = "gemini-2.5-flash",
        customModelID: String = "",
        languageHint: String = "한국어 (영어 전문용어 혼용 가능)",
        autoSleepMinutes: Int = 15,
        hapticsEnabled: Bool = true,
        appendSpaceAfterInsert: Bool = false
    ) {
        self.selectedModelPreset = selectedModelPreset
        self.customModelID = customModelID
        self.languageHint = languageHint
        self.autoSleepMinutes = autoSleepMinutes
        self.hapticsEnabled = hapticsEnabled
        self.appendSpaceAfterInsert = appendSpaceAfterInsert
    }

    public var effectiveModelID: String {
        if selectedModelPreset == "custom" {
            let trimmed = customModelID.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "gemini-2.5-flash" : trimmed
        }
        return selectedModelPreset
    }
}
