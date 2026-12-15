#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import Foundation

/// Shared ActivityKit attributes rendered on the iOS Lock Screen and Dynamic Island.
public struct ScrollBreakActivityAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var status: SessionStatus
        public var startedAt: Date
        public var targetEndDate: Date
        public var remainingSecondsWhenPaused: TimeInterval
        public var breakEndsAt: Date?
        public var breakReason: String?
        public var blockedAttempts: Int
        public var progress: Double

        public init(
            status: SessionStatus,
            startedAt: Date,
            targetEndDate: Date,
            remainingSecondsWhenPaused: TimeInterval = 0,
            breakEndsAt: Date? = nil,
            breakReason: String? = nil,
            blockedAttempts: Int = 0,
            progress: Double = 0
        ) {
            self.status = status
            self.startedAt = startedAt
            self.targetEndDate = targetEndDate
            self.remainingSecondsWhenPaused = remainingSecondsWhenPaused
            self.breakEndsAt = breakEndsAt
            self.breakReason = breakReason
            self.blockedAttempts = blockedAttempts
            self.progress = progress
        }
    }

    public var sessionID: UUID
    public var sessionTitle: String
    public var taskTitle: String?
    public var objective: String?
    public var totalMinutes: Int
    public var strictModeEnabled: Bool
    public var blockedTargetCount: Int

    public init(
        sessionID: UUID,
        sessionTitle: String,
        taskTitle: String?,
        objective: String?,
        totalMinutes: Int,
        strictModeEnabled: Bool,
        blockedTargetCount: Int = 0
    ) {
        self.sessionID = sessionID
        self.sessionTitle = sessionTitle
        self.taskTitle = taskTitle
        self.objective = objective
        self.totalMinutes = totalMinutes
        self.strictModeEnabled = strictModeEnabled
        self.blockedTargetCount = blockedTargetCount
    }
}
#endif
