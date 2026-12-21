import Foundation
import Security

public final class SharedStore {
    public static let shared = SharedStore()

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Keys {
        static let settings = "typeless.settings"
        static let dictionary = "typeless.dictionary"
        static let sessionSnapshot = "typeless.sessionSnapshot"
        static let pendingContext = "typeless.pendingContext"
        static let latestResult = "typeless.latestResult"
        static let hasAPIKey = "typeless.hasAPIKey"
        static let lastMode = "typeless.lastMode"
    }

    public init(suiteName: String = AppConstants.appGroupID) {
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
    }

    public var isAppGroupAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppConstants.appGroupID) != nil
    }

    public var sharedRecordingFileURL: URL {
        let baseDirectory = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: AppConstants.appGroupID
        ) ?? FileManager.default.temporaryDirectory
        return baseDirectory.appendingPathComponent("typeless_recording.m4a")
    }

    // MARK: - Settings

    public func loadSettings() -> AppSettings {
        load(AppSettings.self, forKey: Keys.settings) ?? AppSettings()
    }

    public func saveSettings(_ settings: AppSettings) {
        save(settings, forKey: Keys.settings)
    }

    // MARK: - Personal Dictionary

    public func loadDictionary() -> [DictionaryEntry] {
        load([DictionaryEntry].self, forKey: Keys.dictionary) ?? []
    }

    public func saveDictionary(_ entries: [DictionaryEntry]) {
        save(entries, forKey: Keys.dictionary)
    }

    // MARK: - Session State

    public func loadSessionSnapshot() -> SessionSnapshot {
        load(SessionSnapshot.self, forKey: Keys.sessionSnapshot) ?? SessionSnapshot()
    }

    public func saveSessionSnapshot(_ snapshot: SessionSnapshot) {
        save(snapshot, forKey: Keys.sessionSnapshot)
    }

    // MARK: - Pending Command Context

    public func loadPendingContext() -> PendingCommandContext? {
        load(PendingCommandContext.self, forKey: Keys.pendingContext)
    }

    public func savePendingContext(_ context: PendingCommandContext?) {
        if let context {
            save(context, forKey: Keys.pendingContext)
        } else {
            defaults.removeObject(forKey: Keys.pendingContext)
        }
    }

    // MARK: - Latest Result

    public func loadLatestResult() -> TranscriptionResult? {
        load(TranscriptionResult.self, forKey: Keys.latestResult)
    }

    public func saveLatestResult(_ result: TranscriptionResult?) {
        if let result {
            save(result, forKey: Keys.latestResult)
        } else {
            defaults.removeObject(forKey: Keys.latestResult)
        }
    }

    public func markLatestResultConsumed() {
        guard var latest = loadLatestResult(), !latest.consumedByKeyboard else { return }
        latest.consumedByKeyboard = true
        saveLatestResult(latest)
    }

    // MARK: - API Key Status Flag (readable by Keyboard Extension without exposing secret)

    public var hasConfiguredAPIKey: Bool {
        get { defaults.bool(forKey: Keys.hasAPIKey) }
        set { defaults.set(newValue, forKey: Keys.hasAPIKey) }
    }

    public var preferredMode: DictationMode {
        get {
            guard let raw = defaults.string(forKey: Keys.lastMode),
                  let mode = DictationMode(rawValue: raw) else {
                return .dictation
            }
            return mode
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.lastMode)
        }
    }

    // MARK: - Generic Codable Helpers

    private func load<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private func save<T: Encodable>(_ value: T, forKey key: String) {
        guard let data = try? encoder.encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}

// MARK: - Keychain Helper (Main App Only)

public enum APIKeyStore {
    public static func saveAPIKey(_ key: String) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8) else { return }

        deleteAPIKey()

        guard !trimmed.isEmpty else {
            SharedStore.shared.hasConfiguredAPIKey = false
            return
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: AppConstants.keychainService,
            kSecAttrAccount as String: AppConstants.keychainAPIKeyAccount,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            throw NSError(
                domain: NSOSStatusErrorDomain,
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Keychain 저장에 실패했습니다 (code: \(status))."]
            )
        }
        SharedStore.shared.hasConfiguredAPIKey = true
    }

    public static func loadAPIKey() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: AppConstants.keychainService,
            kSecAttrAccount as String: AppConstants.keychainAPIKeyAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8) else {
            return ""
        }
        return key
    }

    public static func deleteAPIKey() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: AppConstants.keychainService,
            kSecAttrAccount as String: AppConstants.keychainAPIKeyAccount
        ]
        SecItemDelete(query as CFDictionary)
        SharedStore.shared.hasConfiguredAPIKey = false
    }
}
