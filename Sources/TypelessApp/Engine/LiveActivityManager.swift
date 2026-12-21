import ActivityKit
import Foundation

@MainActor
public final class LiveActivityManager {
    private var currentActivity: Activity<TypelessActivityAttributes>?

    public init() {
        // Re-attach to any existing Live Activity if the app was relaunched.
        currentActivity = Activity<TypelessActivityAttributes>.activities.first
    }

    public var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    public func startOrUpdate(
        phase: SessionPhase,
        mode: DictationMode,
        recordingStartedAt: Date? = nil,
        statusMessage: String,
        lastPreview: String = "",
        audioLevel: Float = 0
    ) {
        guard areActivitiesEnabled else { return }

        let state = TypelessActivityAttributes.ContentState(
            phase: phase,
            mode: mode,
            recordingStartedAt: recordingStartedAt,
            statusMessage: statusMessage,
            lastPreview: String(lastPreview.prefix(80)),
            audioLevel: audioLevel
        )

        if let activity = currentActivity ?? Activity<TypelessActivityAttributes>.activities.first {
            currentActivity = activity
            Task {
                await activity.update(ActivityContent(state: state, staleDate: nil))
            }
        } else {
            let attributes = TypelessActivityAttributes()
            do {
                let activity = try Activity<TypelessActivityAttributes>.request(
                    attributes: attributes,
                    content: ActivityContent(state: state, staleDate: nil),
                    pushType: nil
                )
                currentActivity = activity
            } catch {
                // Live Activity request can fail if the app is already backgrounded;
                // audio session still runs normally.
                print("[LiveActivityManager] Failed to start Live Activity: \(error.localizedDescription)")
            }
        }
    }

    public func endAll() {
        let finalState = TypelessActivityAttributes.ContentState(
            phase: .inactive,
            mode: .dictation,
            recordingStartedAt: nil,
            statusMessage: "세션 종료됨"
        )

        let activities = Activity<TypelessActivityAttributes>.activities
        currentActivity = nil

        for activity in activities {
            Task {
                await activity.end(
                    ActivityContent(state: finalState, staleDate: nil),
                    dismissalPolicy: .immediate
                )
            }
        }
    }
}
