import Foundation

/// Standard focus session durations offered in ScrollBreak.
public enum SessionPreset: Int, Codable, CaseIterable, Sendable, Identifiable {
    case short = 25
    case medium = 50
    case deep = 90

    public var id: Int { rawValue }

    public var minutes: Int { rawValue }

    public var durationSeconds: TimeInterval {
        TimeInterval(rawValue * 60)
    }

    public var title: String {
        "\(rawValue) min"
    }

    public var subtitle: String {
        switch self {
        case .short:
            return "Quick Sprint"
        case .medium:
            return "Study Block"
        case .deep:
            return "Deep Work"
        }
    }
}

/// Lifecycle state of an active or historical focus session.
public enum SessionStatus: String, Codable, Sendable, Equatable {
    case active
    case paused
    case onBreak
    case cooldownPending
    case completed
    case cancelled
}

/// Configuration for anti-impulse protections during a session.
public struct AntiImpulseConfig: Codable, Sendable, Equatable {
    /// Duration in seconds the user must wait after requesting an early end (default: 300s / 5 min).
    public var cooldownDurationSeconds: TimeInterval
    /// When true, early ending is locked until `strictCommitmentEndDate` (or full session completion).
    public var strictModeEnabled: Bool
    /// Optional explicit commitment period in minutes for strict mode (clamped to session duration).
    public var strictCommitmentMinutes: Int

    public init(
        cooldownDurationSeconds: TimeInterval = 300,
        strictModeEnabled: Bool = false,
        strictCommitmentMinutes: Int = 25
    ) {
        self.cooldownDurationSeconds = max(0, cooldownDurationSeconds)
        self.strictModeEnabled = strictModeEnabled
        self.strictCommitmentMinutes = max(5, strictCommitmentMinutes)
    }
}

/// Represents a manually started or recovered focus session.
public struct FocusSession: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var title: String
    public var taskTitle: String?
    public var objective: String?
    public var plannedDurationSeconds: TimeInterval
    public var startedAt: Date
    public var targetEndDate: Date
    public var pausedAt: Date?
    public var breakStartedAt: Date?
    public var breakEndsAt: Date?
    public var breakReason: String?
    public var accumulatedPausedSeconds: TimeInterval
    public var cooldownRequestedAt: Date?
    public var cooldownExpiresAt: Date?
    public var endedAt: Date?
    public var status: SessionStatus
    public var antiImpulse: AntiImpulseConfig
    public var blockedAttemptsDuringSession: Int
    public var interventionsCount: Int
    public var interventionsReturnedToStudy: Int
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String = "Study Focus",
        taskTitle: String? = nil,
        objective: String? = nil,
        plannedDurationSeconds: TimeInterval,
        startedAt: Date,
        antiImpulse: AntiImpulseConfig = AntiImpulseConfig(),
        status: SessionStatus = .active
    ) {
        self.id = id
        self.title = title
        self.taskTitle = taskTitle
        self.objective = objective
        self.plannedDurationSeconds = max(60, plannedDurationSeconds)
        self.startedAt = startedAt
        self.targetEndDate = startedAt.addingTimeInterval(max(60, plannedDurationSeconds))
        self.pausedAt = nil
        self.breakStartedAt = nil
        self.breakEndsAt = nil
        self.breakReason = nil
        self.accumulatedPausedSeconds = 0
        self.cooldownRequestedAt = nil
        self.cooldownExpiresAt = nil
        self.endedAt = nil
        self.status = status
        self.antiImpulse = antiImpulse
        self.blockedAttemptsDuringSession = 0
        self.interventionsCount = 0
        self.interventionsReturnedToStudy = 0
        self.updatedAt = startedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        taskTitle = try c.decodeIfPresent(String.self, forKey: .taskTitle)
        objective = try c.decodeIfPresent(String.self, forKey: .objective)
        plannedDurationSeconds = try c.decode(TimeInterval.self, forKey: .plannedDurationSeconds)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        targetEndDate = try c.decode(Date.self, forKey: .targetEndDate)
        pausedAt = try c.decodeIfPresent(Date.self, forKey: .pausedAt)
        breakStartedAt = try c.decodeIfPresent(Date.self, forKey: .breakStartedAt)
        breakEndsAt = try c.decodeIfPresent(Date.self, forKey: .breakEndsAt)
        breakReason = try c.decodeIfPresent(String.self, forKey: .breakReason)
        accumulatedPausedSeconds = try c.decodeIfPresent(TimeInterval.self, forKey: .accumulatedPausedSeconds) ?? 0
        cooldownRequestedAt = try c.decodeIfPresent(Date.self, forKey: .cooldownRequestedAt)
        cooldownExpiresAt = try c.decodeIfPresent(Date.self, forKey: .cooldownExpiresAt)
        endedAt = try c.decodeIfPresent(Date.self, forKey: .endedAt)
        status = try c.decode(SessionStatus.self, forKey: .status)
        antiImpulse = try c.decode(AntiImpulseConfig.self, forKey: .antiImpulse)
        blockedAttemptsDuringSession = try c.decodeIfPresent(Int.self, forKey: .blockedAttemptsDuringSession) ?? 0
        interventionsCount = try c.decodeIfPresent(Int.self, forKey: .interventionsCount) ?? 0
        interventionsReturnedToStudy = try c.decodeIfPresent(Int.self, forKey: .interventionsReturnedToStudy) ?? 0
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? startedAt
    }

    /// Remaining active focus seconds at a given point in time.
    public func remainingSeconds(at now: Date) -> TimeInterval {
        switch status {
        case .completed, .cancelled:
            return 0
        case .paused:
            guard let pausedAt else {
                return max(0, targetEndDate.timeIntervalSince(now))
            }
            return max(0, targetEndDate.timeIntervalSince(pausedAt))
        case .onBreak:
            guard let breakStartedAt else {
                return max(0, targetEndDate.timeIntervalSince(now))
            }
            return max(0, targetEndDate.timeIntervalSince(breakStartedAt))
        case .active, .cooldownPending:
            return max(0, targetEndDate.timeIntervalSince(now))
        }
    }

    /// Remaining seconds for an active Eating/Resting break.
    public func breakRemainingSeconds(at now: Date) -> TimeInterval {
        guard status == .onBreak, let breakEndsAt else { return 0 }
        return max(0, breakEndsAt.timeIntervalSince(now))
    }

    /// Elapsed focused seconds (excluding paused/break time) at a given point in time.
    public func elapsedFocusedSeconds(at now: Date) -> TimeInterval {
        let effectiveNow = endedAt ?? pausedAt ?? breakStartedAt ?? now
        let wallElapsed = effectiveNow.timeIntervalSince(startedAt)
        let focused = wallElapsed - accumulatedPausedSeconds
        return min(plannedDurationSeconds, max(0, focused))
    }

    /// Progress fraction from 0.0 to 1.0.
    public func progress(at now: Date) -> Double {
        guard plannedDurationSeconds > 0 else { return 0 }
        let remaining = remainingSeconds(at: now)
        let elapsed = plannedDurationSeconds - remaining
        return min(1.0, max(0.0, elapsed / plannedDurationSeconds))
    }

    /// Strict commitment unlock date, if Strict Mode is enabled.
    public var strictUnlockDate: Date? {
        guard antiImpulse.strictModeEnabled else { return nil }
        let strictDuration = min(
            plannedDurationSeconds,
            TimeInterval(antiImpulse.strictCommitmentMinutes * 60)
        )
        return startedAt.addingTimeInterval(strictDuration + accumulatedPausedSeconds)
    }

    /// Whether the session is actively enforcing distraction blocking (true for active, paused, onBreak, or cooldownPending).
    public var isEnforcingBlock: Bool {
        switch status {
        case .active, .paused, .onBreak, .cooldownPending:
            return true
        case .completed, .cancelled:
            return false
        }
    }
}
