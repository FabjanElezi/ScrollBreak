import ActivityKit
import Foundation
import ScrollBreakCore
import WidgetKit

/// Coordinates ActivityKit Live Activities (Lock Screen + Dynamic Island) and WidgetKit timeline reloads.
@MainActor
public final class LiveActivityManager {
    public static let shared = LiveActivityManager()

    public private(set) var lastError: String?
    private var activeSessionID: UUID?
    private var pendingTask: Task<Void, Never>?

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

        // Do not start a brand new Live Activity for a session whose timer already expired unless it's paused or on break.
        if session.status != .paused && session.status != .onBreak && session.targetEndDate <= now {
            endAll()
            return
        }

        let state = ScrollBreakActivityAttributes.ContentState(
            status: session.status,
            startedAt: session.startedAt,
            targetEndDate: session.targetEndDate,
            remainingSecondsWhenPaused: session.remainingSeconds(at: now),
            breakEndsAt: session.breakEndsAt,
            breakReason: session.breakReason,
            blockedAttempts: session.blockedAttemptsDuringSession,
            progress: session.progress(at: now)
        )
        let staleDate: Date?
        if session.status == .paused {
            staleDate = nil
        } else if session.status == .onBreak, let breakEnd = session.breakEndsAt {
            staleDate = max(now.addingTimeInterval(1), breakEnd)
        } else {
            staleDate = max(now.addingTimeInterval(1), session.targetEndDate)
        }
        let content = ActivityContent(state: state, staleDate: staleDate)
        let targetID = session.id
        let enabled = areLiveActivitiesEnabled

        let attributes = ScrollBreakActivityAttributes(
            sessionID: session.id,
            sessionTitle: session.title,
            taskTitle: session.taskTitle,
            objective: session.objective,
            totalMinutes: max(1, Int(session.plannedDurationSeconds / 60)),
            strictModeEnabled: session.antiImpulse.strictModeEnabled,
            blockedTargetCount: blockedTargetCount
        )

        enqueueOperation { [weak self] in
            let errorMessage = await Self.performActivitySync(
                targetID: targetID,
                attributes: attributes,
                content: content,
                areLiveActivitiesEnabled: enabled
            )
            await MainActor.run {
                self?.activeSessionID = errorMessage == nil ? targetID : nil
                self?.lastError = errorMessage
            }
        }
    }

    public func endAll() {
        activeSessionID = nil
        enqueueOperation {
            await Self.performEndAll()
        }
    }

    public func reloadHomeWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Chains ActivityKit async operations in strict FIFO order so `endAll()` never races with `request(...)`.
    private func enqueueOperation(_ work: @escaping @Sendable () async -> Void) {
        let previous = pendingTask
        pendingTask = Task.detached(priority: .userInitiated) {
            await previous?.value
            await work()
        }
    }

    nonisolated private static func performActivitySync(
        targetID: UUID,
        attributes: ScrollBreakActivityAttributes,
        content: ActivityContent<ScrollBreakActivityAttributes.ContentState>,
        areLiveActivitiesEnabled: Bool
    ) async -> String? {
        let existing = Activity<ScrollBreakActivityAttributes>.activities
        let matching = existing.filter { $0.attributes.sessionID == targetID }
        let stale = existing.filter { $0.attributes.sessionID != targetID }

        // Remove any leftover activities from older sessions so two pills never compete in Dynamic Island.
        for oldActivity in stale {
            await oldActivity.end(nil, dismissalPolicy: .immediate)
        }

        if !matching.isEmpty {
            for activity in matching {
                await activity.update(content)
            }
            return nil
        }

        guard areLiveActivitiesEnabled else {
            return "Live Activities are disabled in iPhone Settings → ScrollBreak."
        }

        do {
            _ = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    nonisolated private static func performEndAll() async {
        let activities = Activity<ScrollBreakActivityAttributes>.activities
        guard !activities.isEmpty else { return }
        for activity in activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
