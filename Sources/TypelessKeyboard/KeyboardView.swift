import SwiftUI

struct KeyboardView: View {
    @ObservedObject var viewModel: KeyboardViewModel
    let needsInputModeSwitchKey: Bool

    let onNextKeyboard: () -> Void
    let onInsertSpace: () -> Void
    let onInsertNewline: () -> Void
    let onDeleteBackward: () -> Void
    let onUndoLastInsertion: () -> Void

    @State private var deleteRepeatTimer: Timer?

    var body: some View {
        VStack(spacing: 10) {
            topModeAndStatusBar
            Spacer(minLength: 2)
            centerActionArea
            Spacer(minLength: 2)
            bottomUtilityBar
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .onDisappear {
            stopDeleteRepeat()
        }
    }

    // MARK: - Top Bar

    private var topModeAndStatusBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                modePill(mode: .dictation)
                modePill(mode: .command)
            }
            .padding(3)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(Capsule())

            Spacer()

            HStack(spacing: 6) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 8, height: 8)

                Text(statusLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if viewModel.isSessionAlive && !viewModel.isRecording && !viewModel.isProcessing {
                    Button {
                        viewModel.stopBackgroundSession()
                    } label: {
                        Image(systemName: "power")
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                            .padding(5)
                            .background(Color(.tertiarySystemFill))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func modePill(mode: DictationMode) -> some View {
        let isSelected = viewModel.selectedMode == mode
        return Button {
            viewModel.selectMode(mode)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: mode.iconName)
                    .font(.caption2)
                Text(mode.shortLabel)
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isSelected ? (mode == .command ? Color.purple : Color.indigo) : Color.clear)
            .foregroundStyle(isSelected ? .white : .secondary)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isRecording || viewModel.isProcessing)
    }

    // MARK: - Center Action Area

    @ViewBuilder
    private var centerActionArea: some View {
        if !viewModel.hasFullAccess {
            VStack(spacing: 8) {
                Image(systemName: "lock.shield")
                    .font(.title2)
                    .foregroundStyle(.orange)
                Text("전체 접근 허용이 필요합니다")
                    .font(.subheadline.bold())
                Text("설정 > 일반 > 키보드 > Typeless에서 ‘전체 접근 허용’을 켜 주세요.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
        } else if !viewModel.hasAPIKey {
            VStack(spacing: 8) {
                Text("Gemini API 키를 먼저 등록해 주세요")
                    .font(.subheadline.bold())
                Link(destination: AppConstants.settingsURL) {
                    Label("Typeless 앱에서 설정하기", systemImage: "key.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Color.indigo)
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }
        } else if !viewModel.isSessionAlive {
            // Extension-safe SwiftUI Link opens Container App to activate AudioSession + Live Activity
            VStack(spacing: 8) {
                Link(destination: AppConstants.startSessionURL) {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.circle.fill")
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("백그라운드 음성 세션 켜기")
                                .font(.subheadline.bold())
                            Text("1회 켜면 앱 전환 없이 바로 받아쓰기 가능")
                                .font(.caption2)
                                .opacity(0.9)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Color.indigo.gradient)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }

                if let error = viewModel.snapshot.errorMessage, !error.isEmpty {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                }
            }
        } else {
            activeRecorderView
        }
    }

    private var activeRecorderView: some View {
        VStack(spacing: 8) {
            // Context / status pill
            if let banner = viewModel.statusBanner {
                Text(banner)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.green)
                    .transition(.opacity)
            } else if let error = viewModel.snapshot.errorMessage, viewModel.snapshot.phase == .error {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            } else if !viewModel.selectedTextPreview.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "text.cursor")
                        .font(.caption2)
                    Text("선택됨 (\(viewModel.selectedTextPreview.count)자) · AI 명령으로 편집 가능")
                        .font(.caption2.weight(.medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(Color.purple.opacity(0.14))
                .foregroundStyle(.purple)
                .clipShape(Capsule())
            }

            HStack(spacing: 18) {
                if viewModel.isRecording {
                    Button {
                        viewModel.cancelRecording()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                            .frame(width: 42, height: 42)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                // Main tactile Mic / Stop button
                Button {
                    viewModel.toggleRecording()
                } label: {
                    ZStack {
                        if viewModel.isRecording {
                            Circle()
                                .fill(Color.red.opacity(0.2))
                                .frame(
                                    width: 76 + CGFloat(viewModel.snapshot.audioLevel) * 28,
                                    height: 76 + CGFloat(viewModel.snapshot.audioLevel) * 28
                                )
                                .animation(.easeOut(duration: 0.1), value: viewModel.snapshot.audioLevel)
                        }

                        Circle()
                            .fill(micButtonGradient)
                            .frame(width: 68, height: 68)
                            .shadow(color: (viewModel.isRecording ? Color.red : Color.indigo).opacity(0.28), radius: 8, y: 3)

                        if viewModel.isProcessing {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: viewModel.isRecording ? "stop.fill" : (viewModel.selectedMode == .command ? "sparkles" : "mic.fill"))
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isProcessing)
                .frame(width: 104, height: 96)

                if viewModel.isRecording, let startedAt = viewModel.snapshot.recordingStartedAt {
                    VStack(spacing: 2) {
                        Text(startedAt, style: .timer)
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(.red)
                        Text("탭해서 입력")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 64)
                }
            }

            if !viewModel.isRecording && !viewModel.isProcessing {
                Text(
                    viewModel.selectedMode == .command
                        ? "눌러서 작성 또는 편집 명령을 말하세요"
                        : "눌러서 자연스럽게 말하면 문장으로 정리됩니다"
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Bottom Utility Bar

    private var bottomUtilityBar: some View {
        HStack(spacing: 8) {
            if needsInputModeSwitchKey {
                keyButton(width: 44, action: onNextKeyboard) {
                    Image(systemName: "globe")
                        .font(.body)
                }
            }

            keyButton(width: 44, disabled: !viewModel.canUndo, action: onUndoLastInsertion) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.subheadline.weight(.medium))
            }

            keyButton(action: onInsertSpace) {
                Text("스페이스")
                    .font(.caption.weight(.medium))
            }

            keyButton(width: 62, action: onInsertNewline) {
                Image(systemName: "return")
                    .font(.subheadline.weight(.medium))
            }

            // Backspace with hold-to-repeat
            Image(systemName: "delete.left")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .frame(width: 52, height: 40)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .onTapGesture {
                    onDeleteBackward()
                }
                .onLongPressGesture(minimumDuration: 0.3, pressing: { isPressing in
                    if isPressing {
                        startDeleteRepeat()
                    } else {
                        stopDeleteRepeat()
                    }
                }, perform: {})
        }
    }

    private func keyButton<Content: View>(
        width: CGFloat? = nil,
        disabled: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Content
    ) -> some View {
        Button(action: action) {
            label()
                .foregroundStyle(disabled ? Color.secondary.opacity(0.4) : Color.primary)
                .frame(maxWidth: width == nil ? .infinity : width, minHeight: 40, maxHeight: 40)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func startDeleteRepeat() {
        stopDeleteRepeat()
        deleteRepeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { _ in
            onDeleteBackward()
        }
    }

    private func stopDeleteRepeat() {
        deleteRepeatTimer?.invalidate()
        deleteRepeatTimer = nil
    }

    // MARK: - Styling Helpers

    private var statusDotColor: Color {
        if !viewModel.isSessionAlive { return .gray }
        switch viewModel.snapshot.phase {
        case .inactive: return .gray
        case .standby, .completed: return .green
        case .recording: return .red
        case .processing: return .indigo
        case .error: return .orange
        }
    }

    private var statusLabel: String {
        if !viewModel.isSessionAlive { return "세션 꺼짐" }
        return viewModel.snapshot.phase.statusText
    }

    private var micButtonGradient: LinearGradient {
        if viewModel.isRecording {
            return LinearGradient(colors: [.red, .pink], startPoint: .topLeading, endPoint: .bottomTrailing)
        } else if viewModel.selectedMode == .command {
            return LinearGradient(colors: [.purple, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
        } else {
            return LinearGradient(colors: [.indigo, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
