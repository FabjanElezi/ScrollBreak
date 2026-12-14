#if os(iOS)
import ActivityKit
import AppIntents
import Foundation
import ScrollBreakCore
import WidgetKit

/// Interactive Live Activity intent compiled into both `ScrollBreak` and `ScrollBreakWidgets`
/// so users can pause or resume directly from Dynamic Island / Lock Screen without opening the app.
@available(iOS 17.0, *)
public struct TogglePauseLiveActivityIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Pause or Resume Focus"
    public static let description = IntentDescription("Pauses or resumes the active ScrollBreak focus timer while keeping shields active.")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let now = Date()
        let engine = FocusSessionEngine()
        var snapshot = LocalStateStore.shared.loadSnapshot()

        guard let active = snapshot.activeSession, active.isEnforcingBlock else {
            return .result()
        }

        if active.status == .paused {
            try? engine.resumeSession(in: &snapshot, at: now)
        } else {
            try? engine.pauseSession(in: &snapshot, at: now)
        }
        LocalStateStore.shared.saveSnapshot(snapshot, at: now)

        if let updated = snapshot.activeSession {
            let state = ScrollBreakActivityAttributes.ContentState(
                status: updated.status,
                startedAt: updated.startedAt,
                targetEndDate: updated.targetEndDate,
                remainingSecondsWhenPaused: updated.remainingSeconds(at: now),
                blockedAttempts: updated.blockedAttemptsDuringSession,
                progress: updated.progress(at: now)
            )
            let content = ActivityContent(state: state, staleDate: updated.targetEndDate)
            for activity in Activity<ScrollBreakActivityAttributes>.activities where activity.attributes.sessionID == updated.id {
                await activity.update(content)
            }
        }

        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
#endif
