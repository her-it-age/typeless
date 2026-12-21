import Foundation

public enum AppConstants {
    public static let urlScheme = "personaltypeless"

    public static var appGroupID: String {
        if let configured = Bundle.main.object(forInfoDictionaryKey: "TypelessAppGroupID") as? String,
           !configured.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !configured.contains("$(") {
            return configured
        }
        return "group.com.personal.typeless"
    }

    public static let keychainService = "com.personal.typeless.keychain"
    public static let keychainAPIKeyAccount = "gemini_api_key"

    public static var startSessionURL: URL {
        URL(string: "\(urlScheme)://start-session")!
    }

    public static var startRecordingURL: URL {
        URL(string: "\(urlScheme)://record")!
    }

    public static var stopSessionURL: URL {
        URL(string: "\(urlScheme)://stop-session")!
    }

    public static var settingsURL: URL {
        URL(string: "\(urlScheme)://settings")!
    }

    public enum DarwinNotification {
        public static let cmdStartRecording = "com.personal.typeless.cmd.startRecording"
        public static let cmdStopRecording = "com.personal.typeless.cmd.stopRecording"
        public static let cmdCancelRecording = "com.personal.typeless.cmd.cancelRecording"
        public static let cmdStopSession = "com.personal.typeless.cmd.stopSession"

        public static let eventStateChanged = "com.personal.typeless.event.stateChanged"
        public static let eventResultReady = "com.personal.typeless.event.resultReady"
    }

    public static let heartbeatIntervalSeconds: TimeInterval = 4.0
    public static let sessionStaleThresholdSeconds: TimeInterval = 14.0
}
