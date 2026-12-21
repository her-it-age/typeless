import ActivityKit
import AVFoundation
import SwiftUI
import UIKit

struct SetupGuideView: View {
    @EnvironmentObject private var coordinator: DictationCoordinator
    let onOpenSettingsTab: () -> Void

    @State private var micPermission: AVAudioApplication.recordPermission = AudioSessionManager.currentPermissionStatus()

    private var liveActivityEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    private var appGroupReady: Bool {
        SharedStore.shared.isAppGroupAvailable
    }

    var body: some View {
        NavigationStack {
            List {
                Section("준비 상태 체크리스트") {
                    statusRow(
                        title: "1. Gemini API 키",
                        detail: coordinator.apiKeyConfigured ? "등록됨" : "설정 탭에서 입력 필요",
                        isReady: coordinator.apiKeyConfigured
                    ) {
                        onOpenSettingsTab()
                    }

                    statusRow(
                        title: "2. 마이크 권한",
                        detail: micPermission == .granted ? "허용됨" : "탭하여 권한 요청",
                        isReady: micPermission == .granted
                    ) {
                        Task {
                            _ = await AudioSessionManager.requestMicrophonePermission()
                            micPermission = AudioSessionManager.currentPermissionStatus()
                        }
                    }

                    statusRow(
                        title: "3. 라이브 액티비티",
                        detail: liveActivityEnabled ? "허용됨 (다이나믹 아일랜드)" : "iOS 설정에서 실시간 현황 켜기",
                        isReady: liveActivityEnabled
                    ) {
                        openAppSettings()
                    }

                    statusRow(
                        title: "4. App Group 공유 저장소",
                        detail: appGroupReady ? AppConstants.appGroupID : "Xcode Signing & Capabilities 확인 필요",
                        isReady: appGroupReady
                    )
                }

                Section("iOS 키보드 활성화 방법") {
                    stepRow(number: "1", text: "아래 버튼을 눌러 iOS 설정의 Typeless 화면으로 이동합니다.")
                    stepRow(number: "2", text: "‘키보드’ 메뉴에서 Typeless 키보드를 켜고, ‘전체 접근 허용(Allow Full Access)’을 활성화합니다.")
                    stepRow(number: "3", text: "카카오톡·메모·메일 등 아무 앱에서 지구본(🌐) 키를 눌러 Typeless 키보드로 전환합니다.")
                    stepRow(number: "4", text: "처음 한 번 ‘백그라운드 세션 켜기’를 누르면 라이브 액티비티가 켜지며, 이후에는 앱 전환 없이 키보드에서 바로 받아쓰기와 AI 음성 명령을 쓸 수 있습니다.")

                    Button {
                        openAppSettings()
                    } label: {
                        Label("iOS 설정에서 키보드 켜기", systemImage: "arrow.up.forward.app")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                }

                Section("음성 명령 모드 사용 팁") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("• 새 글 작성: ‘AI 명령’ 탭 선택 후 “금요일 오후 3시 미팅 가능한지 정중하게 메일 써줘”")
                        Text("• 선택 글 편집: 문장을 드래그해 선택한 뒤 ‘AI 명령’ 모드에서 “더 간결하고 친근하게 바꿔줘” 또는 “자연스러운 영어로 번역해줘”")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("키보드 설정")
            .onAppear {
                micPermission = AudioSessionManager.currentPermissionStatus()
            }
        }
    }

    private func statusRow(
        title: String,
        detail: String,
        isReady: Bool,
        action: (() -> Void)? = nil
    ) -> some View {
        Button {
            action?()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isReady ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(isReady ? .green : .orange)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if action != nil {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func stepRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.bold())
                .frame(width: 22, height: 22)
                .background(Color.accentColor.opacity(0.15))
                .foregroundStyle(Color.accentColor)
                .clipShape(Circle())
            Text(text)
                .font(.subheadline)
        }
        .padding(.vertical, 2)
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
