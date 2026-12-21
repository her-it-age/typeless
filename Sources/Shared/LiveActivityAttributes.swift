import ActivityKit
import Foundation

public struct TypelessActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var phase: SessionPhase
        public var mode: DictationMode
        public var recordingStartedAt: Date?
        public var statusMessage: String
        public var lastPreview: String
        public var audioLevel: Float

        public init(
            phase: SessionPhase,
            mode: DictationMode,
            recordingStartedAt: Date? = nil,
            statusMessage: String,
            lastPreview: String = "",
            audioLevel: Float = 0
        ) {
            self.phase = phase
            self.mode = mode
            self.recordingStartedAt = recordingStartedAt
            self.statusMessage = statusMessage
            self.lastPreview = lastPreview
            self.audioLevel = audioLevel
        }
    }

    public var sessionID: String

    public init(sessionID: String = UUID().uuidString) {
        self.sessionID = sessionID
    }
}
