import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var coordinator: DictationCoordinator

    @State private var apiKeyInput: String = ""
    @State private var showAPIKey = false
    @State private var testStatusMessage: String?
    @State private var testStatusIsError = false
    @State private var isTestingConnection = false

    @State private var draftSettings: AppSettings = AppSettings()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Group {
                            if showAPIKey {
                                TextField("AIza...", text: $apiKeyInput)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                            } else {
                                SecureField("AIza...", text: $apiKeyInput)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                            }
                        }

                        Button {
                            showAPIKey.toggle()
                        } label: {
                            Image(systemName: showAPIKey ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 12) {
                        Button("키 저장") {
                            saveKey()
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            runConnectionTest()
                        } label: {
                            if isTestingConnection {
                                ProgressView()
                            } else {
                                Text("연결 테스트")
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(isTestingConnection || apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if let message = testStatusMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(testStatusIsError ? .red : .green)
                    }
                } header: {
                    Text("Gemini API 키")
                } footer: {
                    Text("API 키는 기기 내 iOS Keychain에만 안전하게 저장되며, 외부 중계 서버 없이 Google Gemini API와 직접 통신합니다.")
                }

                Section("Gemini 모델") {
                    Picker("사용 모델", selection: $draftSettings.selectedModelPreset) {
                        ForEach(GeminiModelPreset.presets) { preset in
                            Text(preset.title).tag(preset.id)
                        }
                    }

                    if draftSettings.selectedModelPreset == "custom" {
                        TextField("모델 ID (예: gemini-3.7-flash)", text: $draftSettings.customModelID)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    if let preset = GeminiModelPreset.presets.first(where: { $0.id == draftSettings.selectedModelPreset }) {
                        Text(preset.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("음성 및 키보드 동작") {
                    TextField("주 사용 언어 힌트", text: $draftSettings.languageHint)

                    Stepper(
                        "무활동 자동 세션 종료: \(draftSettings.autoSleepMinutes)분",
                        value: $draftSettings.autoSleepMinutes,
                        in: 5...60,
                        step: 5
                    )

                    Toggle("햅틱 피드백", isOn: $draftSettings.hapticsEnabled)
                    Toggle("입력 후 띄어쓰기 자동 추가", isOn: $draftSettings.appendSpaceAfterInsert)
                }

                Section("앱 정보") {
                    LabeledContent("활성 모델 ID", value: draftSettings.effectiveModelID)
                    LabeledContent("App Group", value: AppConstants.appGroupID)
                    LabeledContent("URL Scheme", value: "\(AppConstants.urlScheme)://")
                }
            }
            .navigationTitle("설정")
            .onAppear {
                apiKeyInput = APIKeyStore.loadAPIKey()
                draftSettings = coordinator.settings
            }
            .onChange(of: draftSettings) { _, newValue in
                coordinator.updateSettings(newValue)
            }
        }
    }

    private func saveKey() {
        do {
            try coordinator.saveAPIKey(apiKeyInput)
            testStatusIsError = false
            testStatusMessage = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "저장된 API 키를 삭제했습니다."
                : "API 키가 Keychain에 안전하게 저장되었습니다."
        } catch {
            testStatusIsError = true
            testStatusMessage = error.localizedDescription
        }
    }

    private func runConnectionTest() {
        saveKey()
        isTestingConnection = true
        testStatusMessage = nil

        let key = apiKeyInput
        let model = draftSettings.effectiveModelID

        Task {
            do {
                let reply = try await coordinator.testGeminiConnection(apiKey: key, modelID: model)
                testStatusIsError = false
                testStatusMessage = "연결 성공 (\(model)): \(reply.trimmingCharacters(in: .whitespacesAndNewlines))"
            } catch {
                testStatusIsError = true
                testStatusMessage = error.localizedDescription
            }
            isTestingConnection = false
        }
    }
}
