import ActivityKit
import Foundation
import ScrollBreakCore
import WidgetKit

/// Coordinates ActivityKit Live Activities (Lock Screen + Dynamic Island) and WidgetKit timeline reloads.
@MainActor
public final class LiveActivityManager {
    public static let shared = LiveActivityManager()
    private var activeSessionID: UUID?

    private init() {
        self.activeSessionID = Activity<ScrollBreakActivityAttributes>.activities.first?.attributes.sessionID
    }

    public var areLiveActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    public func sync(with session: FocusSession?, blockedTargetCount: Int = 0, at now: Date = Date()) {
        guard let session, session.isEnforcingBlock else {
            endAll()
            return
        }

        let state = ScrollBreakActivityAttributes.ContentState(
            status: session.status,
            startedAt: session.startedAt,
            targetEndDate: session.targetEndDate,
            remainingSecondsWhenPaused: session.remainingSeconds(at: now),
            blockedAttempts: session.blockedAttemptsDuringSession,
            progress: session.progress(at: now)
        )
        let content = ActivityContent(state: state, staleDate: session.targetEndDate)
        let targetID = session.id

        if Activity<ScrollBreakActivityAttributes>.activities.contains(where: { $0.attributes.sessionID == targetID }) {
            activeSessionID = targetID
            Task.detached {
                for activity in Activity<ScrollBreakActivityAttributes>.activities where activity.attributes.sessionID == targetID {
                    await activity.update(content)
                }
            }
            return
        }

        guard areLiveActivitiesEnabled else { return }

        let attributes = ScrollBreakActivityAttributes(
            sessionID: session.id,
            sessionTitle: session.title,
            taskTitle: session.taskTitle,
            objective: session.objective,
            totalMinutes: Int(session.plannedDurationSeconds / 60),
            strictModeEnabled: session.antiImpulse.strictModeEnabled,
            blockedTargetCount: blockedTargetCount
        )

        do {
            _ = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            activeSessionID = session.id
        } catch {
            // Live Activities may fail in Simulator or if user disabled them in Settings; fail silently without disrupting focus blocking.
        }
    }

    public func endAll() {
        activeSessionID = nil
        guard !Activity<ScrollBreakActivityAttributes>.activities.isEmpty else { return }
        Task.detached {
            for activity in Activity<ScrollBreakActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    public func reloadHomeWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}
