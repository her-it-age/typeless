import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject private var coordinator: DictationCoordinator
    let onOpenSettings: () -> Void

    @State private var selectedMode: DictationMode = .dictation
    @State private var sandboxText: String = ""
    @State private var copiedToast = false

    private var isSessionActive: Bool {
        coordinator.snapshot.phase != .inactive
    }

    private var isRecording: Bool {
        coordinator.snapshot.phase == .recording
    }

    private var isProcessing: Bool {
        coordinator.snapshot.phase == .processing
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if coordinator.showReturnToAppBanner && isSessionActive {
                        returnBanner
                    }

                    if !coordinator.apiKeyConfigured {
                        apiKeyWarningBanner
                    }

                    backgroundSessionCard
                    testRecorderCard
                    sandboxOutputCard
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Personal Typeless")
            .onChange(of: coordinator.latestResult) { _, newValue in
                guard let result = newValue, result.source == .mainApp else { return }
                if result.replacedSelection {
                    sandboxText = result.text
                } else if sandboxText.isEmpty {
                    sandboxText = result.text
                } else {
                    sandboxText += "\n" + result.text
                }
            }
        }
    }

    // MARK: - Subviews

    private var returnBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 2) {
                Text("백그라운드 음성 세션 준비 완료")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                Text("왼쪽 상단 뒤로가기(◀)로 이전 앱으로 돌아가 키보드 마이크를 누르세요.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))
            }

            Spacer()

            Button {
                coordinator.showReturnToAppBanner = false
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.green.gradient)
        )
    }

    private var apiKeyWarningBanner: some View {
        Button(action: onOpenSettings) {
            HStack(spacing: 12) {
                Image(systemName: "key.fill")
                    .foregroundStyle(.orange)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Gemini API 키가 필요합니다")
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                    Text("설정 탭에서 Google AI Studio API 키를 등록해 주세요.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
        }
        .buttonStyle(.plain)
    }

    private var backgroundSessionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 10, height: 10)
                    Text("백그라운드 키보드 세션")
                        .font(.headline)
                }
                Spacer()
                Text(coordinator.snapshot.phase.statusText)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(statusColor.opacity(0.15))
                    .foregroundStyle(statusColor)
                    .clipShape(Capsule())
            }

            Text(
                isSessionActive
                    ? "라이브 액티비티로 오디오 세션이 유지되고 있습니다. 카톡·메모·메일 등에서 Typeless 키보드를 열어 앱 전환 없이 바로 녹음할 수 있습니다."
                    : "세션을 켜두면 다른 앱에서 Typeless 키보드로 전환했을 때 앱 이동 없이 즉시 음성 받아쓰기가 가능합니다."
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            if let error = coordinator.snapshot.errorMessage, !error.isEmpty {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            Button {
                if isSessionActive {
                    coordinator.stopBackgroundSession()
                } else {
                    Task {
                        await coordinator.startBackgroundSession()
                    }
                }
            } label: {
                HStack {
                    Image(systemName: isSessionActive ? "stop.circle.fill" : "bolt.circle.fill")
                    Text(isSessionActive ? "백그라운드 세션 종료" : "백그라운드 세션 시작 (라이브 액티비티)")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(isSessionActive ? .red : .accentColor)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var testRecorderCard: some View {
        VStack(spacing: 16) {
            Picker("모드", selection: $selectedMode) {
                ForEach(DictationMode.allCases) { mode in
                    Label(mode.displayName, systemImage: mode.iconName)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Text(selectedMode.helperDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Waveform / Mic button
            VStack(spacing: 12) {
                Button {
                    let contextText = selectedMode == .command && !sandboxText.isEmpty ? sandboxText : nil
                    coordinator.toggleInAppRecording(mode: selectedMode, selectedText: contextText)
                } label: {
                    ZStack {
                        if isRecording {
                            Circle()
                                .fill(Color.red.opacity(0.18))
                                .frame(
                                    width: 100 + CGFloat(coordinator.liveAudioLevel) * 44,
                                    height: 100 + CGFloat(coordinator.liveAudioLevel) * 44
                                )
                                .animation(.easeOut(duration: 0.1), value: coordinator.liveAudioLevel)
                        }

                        Circle()
                            .fill(buttonGradient)
                            .frame(width: 84, height: 84)
                            .shadow(color: (isRecording ? Color.red : Color.accentColor).opacity(0.3), radius: 10, y: 4)

                        if isProcessing {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(1.3)
                        } else {
                            Image(systemName: isRecording ? "stop.fill" : (selectedMode == .command ? "sparkles" : "mic.fill"))
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    }
                }
                .disabled(isProcessing)
                .frame(height: 136)

                if isRecording {
                    HStack(spacing: 16) {
                        Button("취소", role: .destructive) {
                            coordinator.cancelRecording()
                        }
                        .font(.caption.weight(.semibold))

                        Text("말씀을 마치면 가운데 버튼을 눌러 변환하세요")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if isProcessing {
                    Text("Gemini가 음성을 분석하고 문장을 다듬고 있습니다...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(selectedMode == .command && !sandboxText.isEmpty
                         ? "아래 텍스트를 음성 명령으로 편집합니다"
                         : "눌러서 바로 테스트해 보세요")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var sandboxOutputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("테스트 입력창")
                    .font(.headline)
                Spacer()
                if !sandboxText.isEmpty {
                    Button {
                        UIPasteboard.general.string = sandboxText
                        copiedToast = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            copiedToast = false
                        }
                    } label: {
                        Label(copiedToast ? "복사됨" : "복사", systemImage: copiedToast ? "checkmark" : "doc.on.doc")
                            .font(.caption.weight(.semibold))
                    }

                    Button("지우기", role: .destructive) {
                        sandboxText = ""
                    }
                    .font(.caption)
                }
            }

            TextEditor(text: $sandboxText)
                .frame(minHeight: 120)
                .padding(8)
                .background(Color(.tertiarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .topLeading) {
                    if sandboxText.isEmpty {
                        Text("여기에 받아쓰기 결과가 나타나며, Typeless 키보드를 직접 띄워서 테스트할 수도 있습니다.")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var statusColor: Color {
        switch coordinator.snapshot.phase {
        case .inactive: return .gray
        case .standby, .completed: return .green
        case .recording: return .red
        case .processing: return .indigo
        case .error: return .orange
        }
    }

    private var buttonGradient: LinearGradient {
        if isRecording {
            return LinearGradient(colors: [.red, .pink], startPoint: .topLeading, endPoint: .bottomTrailing)
        } else if selectedMode == .command {
            return LinearGradient(colors: [.purple, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
        } else {
            return LinearGradient(colors: [.indigo, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
