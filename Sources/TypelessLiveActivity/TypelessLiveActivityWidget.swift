import ActivityKit
import SwiftUI
import WidgetKit

struct TypelessLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TypelessActivityAttributes.self) { context in
            lockScreenView(state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: iconName(for: context.state))
                            .foregroundStyle(accentColor(for: context.state.phase))
                        Text("Typeless")
                            .font(.caption.bold())
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.mode.shortLabel)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(accentColor(for: context.state.phase).opacity(0.25))
                        .foregroundStyle(accentColor(for: context.state.phase))
                        .clipShape(Capsule())
                }

                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 4) {
                        if context.state.phase == .recording, let startedAt = context.state.recordingStartedAt {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(.red)
                                    .frame(width: 8, height: 8)
                                Text(startedAt, style: .timer)
                                    .font(.headline.monospacedDigit())
                                    .foregroundStyle(.white)
                            }
                        } else {
                            Text(context.state.statusMessage)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }

                        if !context.state.lastPreview.isEmpty && context.state.phase != .recording {
                            Text(context.state.lastPreview)
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.7))
                                .lineLimit(1)
                        }
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Spacer()
                        Link(destination: AppConstants.stopSessionURL) {
                            Label("세션 종료", systemImage: "stop.circle.fill")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.red.opacity(0.25))
                                .foregroundStyle(.red)
                                .clipShape(Capsule())
                        }
                        Spacer()
                    }
                }
            } compactLeading: {
                Image(systemName: iconName(for: context.state))
                    .foregroundStyle(accentColor(for: context.state.phase))
            } compactTrailing: {
                if context.state.phase == .recording, let startedAt = context.state.recordingStartedAt {
                    Text(startedAt, style: .timer)
                        .font(.caption2.monospacedDigit().bold())
                        .foregroundStyle(.red)
                        .frame(maxWidth: 44)
                } else if context.state.phase == .processing {
                    Image(systemName: "sparkles")
                        .foregroundStyle(.indigo)
                } else {
                    Text("대기")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.green)
                }
            } minimal: {
                Image(systemName: iconName(for: context.state))
                    .foregroundStyle(accentColor(for: context.state.phase))
            }
        }
    }

    private func lockScreenView(state: TypelessActivityAttributes.ContentState) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(accentColor(for: state.phase).opacity(0.22))
                    .frame(width: 42, height: 42)
                Image(systemName: iconName(for: state))
                    .font(.headline)
                    .foregroundStyle(accentColor(for: state.phase))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("Typeless")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                    Text(state.mode.shortLabel)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.15))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }

                if state.phase == .recording, let startedAt = state.recordingStartedAt {
                    HStack(spacing: 5) {
                        Text("녹음 중")
                            .font(.caption)
                            .foregroundStyle(.red)
                        Text(startedAt, style: .timer)
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(.white)
                    }
                } else {
                    Text(state.statusMessage)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                }
            }

            Spacer()

            Link(destination: AppConstants.stopSessionURL) {
                Text("종료")
                    .font(.caption2.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.red.opacity(0.28))
                    .foregroundStyle(.red)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func iconName(for state: TypelessActivityAttributes.ContentState) -> String {
        switch state.phase {
        case .recording:
            return "mic.fill"
        case .processing:
            return "sparkles"
        case .error:
            return "exclamationmark.triangle.fill"
        default:
            return state.mode == .command ? "sparkles" : "waveform"
        }
    }

    private func accentColor(for phase: SessionPhase) -> Color {
        switch phase {
        case .inactive: return .gray
        case .standby, .completed: return .green
        case .recording: return .red
        case .processing: return .indigo
        case .error: return .orange
        }
    }
}
