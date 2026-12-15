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
        engine.reconcile(snapshot: &snapshot, at: now)

        guard let active = snapshot.activeSession, active.isEnforcingBlock else {
            LocalStateStore.shared.saveSnapshot(snapshot, at: now)
            for activity in Activity<ScrollBreakActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            NotificationCenter.default.post(name: .scrollBreakExternalStateDidChange, object: nil)
            WidgetCenter.shared.reloadAllTimelines()
            return .result()
        }

        if active.status == .onBreak {
            try? engine.endBreak(in: &snapshot, at: now)
        } else if active.status == .paused {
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
                breakEndsAt: updated.breakEndsAt,
                breakReason: updated.breakReason,
                blockedAttempts: updated.blockedAttemptsDuringSession,
                progress: updated.progress(at: now)
            )
            let staleDate: Date?
            if updated.status == .paused {
                staleDate = nil
            } else if updated.status == .onBreak, let breakEnd = updated.breakEndsAt {
                staleDate = max(now.addingTimeInterval(1), breakEnd)
            } else {
                staleDate = max(now.addingTimeInterval(1), updated.targetEndDate)
            }
            let content = ActivityContent(state: state, staleDate: staleDate)
            for activity in Activity<ScrollBreakActivityAttributes>.activities where activity.attributes.sessionID == updated.id {
                await activity.update(content)
            }
        }

        NotificationCenter.default.post(name: .scrollBreakExternalStateDidChange, object: nil)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
#endif
