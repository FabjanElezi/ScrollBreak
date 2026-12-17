import Foundation

public enum FocusSessionError: Error, LocalizedError, Equatable, Sendable {
    case sessionAlreadyActive
    case noActiveSession
    case invalidTransition
    case lockedByStrictMode(unlockDate: Date)
    case cooldownRequired
    case cooldownStillActive(expiresAt: Date)

    public var errorDescription: String? {
        switch self {
        case .sessionAlreadyActive:
            return "A focus session is already running."
        case .noActiveSession:
            return "There is no active focus session."
        case .invalidTransition:
            return "That action is not valid for the current session state."
        case .lockedByStrictMode(let unlockDate):
            let formatted = DateFormatter.localizedString(from: unlockDate, dateStyle: .none, timeStyle: .short)
            return "Strict Mode is active until \(formatted)."
        case .cooldownRequired:
            return "Start the 5-minute cooldown before ending this session early."
        case .cooldownStillActive(let expiresAt):
            let formatted = DateFormatter.localizedString(from: expiresAt, dateStyle: .none, timeStyle: .short)
            return "Cooldown is still active until \(formatted)."
        }
    }
}

/// Pure, deterministic state machine managing focus sessions and daily stat updates.
public struct FocusSessionEngine: Sendable {
    private let policy = AntiImpulsePolicy()
    private let scheduleEvaluator = ScheduleEvaluator()

    public init() {}

    /// Starts a new focus session if none is currently active.
    public func startSession(
        in snapshot: inout SharedStateSnapshot,
        preset: SessionPreset,
        title: String = "Study Focus",
        taskTitle: String? = nil,
        objective: String? = nil,
        strictMode: Bool,
        at now: Date = Date()
    ) throws -> FocusSession {
        reconcile(snapshot: &snapshot, at: now)

        if let existing = snapshot.activeSession, existing.isEnforcingBlock {
            throw FocusSessionError.sessionAlreadyActive
        }

        let cooldownSeconds = snapshot.preferences.cooldownEnabled
            ? snapshot.preferences.cooldownDurationSeconds
            : 0
        let antiImpulse = AntiImpulseConfig(
            cooldownDurationSeconds: cooldownSeconds,
            strictModeEnabled: strictMode,
            strictCommitmentMinutes: min(preset.minutes, snapshot.preferences.strictModeCommitmentMinutes)
        )
        let cleanedObjective = objective?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedTask = taskTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = (cleanedTask?.isEmpty == false) ? cleanedTask! : title

        let session = FocusSession(
            title: resolvedTitle,
            taskTitle: (cleanedTask?.isEmpty == false) ? cleanedTask : nil,
            objective: (cleanedObjective?.isEmpty == false) ? cleanedObjective : nil,
            plannedDurationSeconds: preset.durationSeconds,
            startedAt: now,
            antiImpulse: antiImpulse,
            status: .active
        )
        snapshot.activeSession = session
        snapshot.scrollPassExpiresAt = nil
        snapshot.pendingChallengeTriggeredAt = nil
        snapshot.pendingChallengeAppName = nil
        return session
    }

    /// Pauses an active session (blocking remains enforced while paused).
    public func pauseSession(in snapshot: inout SharedStateSnapshot, at now: Date = Date()) throws {
        reconcile(snapshot: &snapshot, at: now)
        guard var session = snapshot.activeSession else { throw FocusSessionError.noActiveSession }
        guard session.status == .active || session.status == .cooldownPending else {
            throw FocusSessionError.invalidTransition
        }

        session.status = .paused
        session.pausedAt = now
        session.cooldownRequestedAt = nil
        session.cooldownExpiresAt = nil
        session.updatedAt = now
        snapshot.activeSession = session
    }

    /// Resumes a paused session, shifting `targetEndDate` forward by the paused duration.
    public func resumeSession(in snapshot: inout SharedStateSnapshot, at now: Date = Date()) throws {
        guard var session = snapshot.activeSession else { throw FocusSessionError.noActiveSession }
        guard session.status == .paused, let pausedAt = session.pausedAt else {
            throw FocusSessionError.invalidTransition
        }

        let pausedInterval = max(0, now.timeIntervalSince(pausedAt))
        session.accumulatedPausedSeconds += pausedInterval
        session.targetEndDate = session.targetEndDate.addingTimeInterval(pausedInterval)
        session.pausedAt = nil
        session.status = .active
        session.updatedAt = now
        snapshot.activeSession = session
    }

    /// Starts an Eating/Resting break that freezes the focus countdown and allows break-friendly sites such as YouTube.
    public func startBreak(
        in snapshot: inout SharedStateSnapshot,
        minutes: Int = 15,
        reason: String = "Eating / Resting",
        at now: Date = Date()
    ) throws {
        reconcile(snapshot: &snapshot, at: now)
        guard var session = snapshot.activeSession else { throw FocusSessionError.noActiveSession }
        guard session.status == .active || session.status == .cooldownPending || session.status == .paused else {
            throw FocusSessionError.invalidTransition
        }

        if session.status == .paused, let pausedAt = session.pausedAt {
            let pausedInterval = max(0, now.timeIntervalSince(pausedAt))
            session.accumulatedPausedSeconds += pausedInterval
            session.targetEndDate = session.targetEndDate.addingTimeInterval(pausedInterval)
            session.pausedAt = nil
        }

        let clampedMinutes = max(1, min(90, minutes))
        session.status = .onBreak
        session.breakStartedAt = now
        session.breakEndsAt = now.addingTimeInterval(TimeInterval(clampedMinutes * 60))
        session.breakReason = reason
        session.cooldownRequestedAt = nil
        session.cooldownExpiresAt = nil
        session.updatedAt = now
        snapshot.activeSession = session
    }

    /// Ends an active break early (or on expiration) and resumes the study focus countdown.
    public func endBreak(in snapshot: inout SharedStateSnapshot, at now: Date = Date()) throws {
        guard var session = snapshot.activeSession else { throw FocusSessionError.noActiveSession }
        guard session.status == .onBreak, let breakStartedAt = session.breakStartedAt else {
            throw FocusSessionError.invalidTransition
        }

        let breakInterval = max(0, now.timeIntervalSince(breakStartedAt))
        session.accumulatedPausedSeconds += breakInterval
        session.targetEndDate = session.targetEndDate.addingTimeInterval(breakInterval)
        session.breakStartedAt = nil
        session.breakEndsAt = nil
        session.breakReason = nil
        session.status = .active
        session.updatedAt = now
        snapshot.activeSession = session
    }

    /// Initiates the anti-impulse cooldown before allowing an early cancellation.
    public func requestEarlyEndCooldown(in snapshot: inout SharedStateSnapshot, at now: Date = Date()) throws -> EarlyEndEvaluation {
        reconcile(snapshot: &snapshot, at: now)
        guard var session = snapshot.activeSession, session.isEnforcingBlock else {
            throw FocusSessionError.noActiveSession
        }

        let evaluation = policy.evaluateEarlyEnd(for: session, at: now)
        switch evaluation {
        case .lockedByStrictMode(let unlockDate, _):
            throw FocusSessionError.lockedByStrictMode(unlockDate: unlockDate)
        case .requiresCooldownStart(let cooldownSeconds):
            // If paused or on break, fold elapsed freeze time before starting cooldown.
            if session.status == .paused, let pausedAt = session.pausedAt {
                let pausedInterval = max(0, now.timeIntervalSince(pausedAt))
                session.accumulatedPausedSeconds += pausedInterval
                session.targetEndDate = session.targetEndDate.addingTimeInterval(pausedInterval)
                session.pausedAt = nil
            } else if session.status == .onBreak, let breakStartedAt = session.breakStartedAt {
                let breakInterval = max(0, now.timeIntervalSince(breakStartedAt))
                session.accumulatedPausedSeconds += breakInterval
                session.targetEndDate = session.targetEndDate.addingTimeInterval(breakInterval)
                session.breakStartedAt = nil
                session.breakEndsAt = nil
                session.breakReason = nil
            }
            session.status = .cooldownPending
            session.cooldownRequestedAt = now
            session.cooldownExpiresAt = now.addingTimeInterval(cooldownSeconds)
            session.updatedAt = now
            snapshot.activeSession = session
            return .cooldownInProgress(
                expiresAt: session.cooldownExpiresAt!,
                remainingSeconds: cooldownSeconds
            )
        case .cooldownInProgress, .readyForConfirmedCancellation:
            return evaluation
        }
    }

    /// Cancels a pending cooldown and returns the session to normal active focus.
    public func cancelCooldown(in snapshot: inout SharedStateSnapshot, at now: Date = Date()) throws {
        reconcile(snapshot: &snapshot, at: now)
        guard var session = snapshot.activeSession else { throw FocusSessionError.noActiveSession }
        guard session.status == .cooldownPending else { throw FocusSessionError.invalidTransition }
        session.status = .active
        session.cooldownRequestedAt = nil
        session.cooldownExpiresAt = nil
        session.updatedAt = now
        snapshot.activeSession = session
    }

    /// Ends the session early after verifying Strict Mode and cooldown requirements.
    public func confirmEarlyEnd(in snapshot: inout SharedStateSnapshot, at now: Date = Date()) throws -> FocusSession {
        reconcile(snapshot: &snapshot, at: now)
        guard var session = snapshot.activeSession, session.isEnforcingBlock else {
            throw FocusSessionError.noActiveSession
        }

        let evaluation = policy.evaluateEarlyEnd(for: session, at: now)
        switch evaluation {
        case .lockedByStrictMode(let unlockDate, _):
            throw FocusSessionError.lockedByStrictMode(unlockDate: unlockDate)
        case .requiresCooldownStart:
            throw FocusSessionError.cooldownRequired
        case .cooldownInProgress(let expiresAt, _):
            throw FocusSessionError.cooldownStillActive(expiresAt: expiresAt)
        case .readyForConfirmedCancellation:
            let elapsed = session.elapsedFocusedSeconds(at: now)
            session.status = .cancelled
            session.endedAt = now
            session.updatedAt = now
            snapshot.activeSession = nil
            snapshot.sessionHistory.insert(session, at: 0)
            recordSessionOutcome(
                in: &snapshot,
                focusedSeconds: elapsed,
                completed: false,
                date: now
            )
            return session
        }
    }

    /// Reconciles break expiration, scroll pass expiration, and active session completion if `now >= targetEndDate`.
    @discardableResult
    public func reconcile(snapshot: inout SharedStateSnapshot, at now: Date = Date()) -> FocusSession? {
        if let passExpiresAt = snapshot.scrollPassExpiresAt, now >= passExpiresAt {
            snapshot.scrollPassExpiresAt = nil
        }
        if let triggeredAt = snapshot.pendingChallengeTriggeredAt, now.timeIntervalSince(triggeredAt) > 120 {
            snapshot.pendingChallengeTriggeredAt = nil
            snapshot.pendingChallengeAppName = nil
        }

        guard var session = snapshot.activeSession else { return nil }

        // Auto-resume focus when a scheduled Eating/Resting break timer expires.
        if session.status == .onBreak,
           let breakStartedAt = session.breakStartedAt,
           let breakEndsAt = session.breakEndsAt,
           now >= breakEndsAt {
            let breakInterval = max(0, breakEndsAt.timeIntervalSince(breakStartedAt))
            session.accumulatedPausedSeconds += breakInterval
            session.targetEndDate = session.targetEndDate.addingTimeInterval(breakInterval)
            session.breakStartedAt = nil
            session.breakEndsAt = nil
            session.breakReason = nil
            session.status = .active
            session.updatedAt = breakEndsAt
            snapshot.activeSession = session
        }

        guard session.status == .active || session.status == .cooldownPending else {
            return nil
        }
        guard now >= session.targetEndDate else {
            return nil
        }

        session.status = .completed
        session.endedAt = session.targetEndDate
        session.updatedAt = now
        snapshot.activeSession = nil
        snapshot.sessionHistory.insert(session, at: 0)
        recordSessionOutcome(
            in: &snapshot,
            focusedSeconds: session.plannedDurationSeconds,
            completed: true,
            date: session.targetEndDate
        )
        markMatchingCustomMissionCompleted(in: &snapshot, for: session, at: session.targetEndDate)
        return session
    }

    private func markMatchingCustomMissionCompleted(
        in snapshot: inout SharedStateSnapshot,
        for session: FocusSession,
        at date: Date,
        calendar: Calendar = .current
    ) {
        let candidate = (session.taskTitle ?? session.title)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !candidate.isEmpty, candidate != "study focus" else { return }

        let dayKey = DailyStatistics.dateKey(for: date, calendar: calendar)
        for index in snapshot.dailyMissions.indices where snapshot.dailyMissions[index].kind == .customObjective {
            let missionTitle = snapshot.dailyMissions[index].title.lowercased()
            if missionTitle == candidate || missionTitle.hasPrefix("\(candidate) (") {
                snapshot.dailyMissions[index].manualCompletedDateKey = dayKey
                snapshot.dailyMissions[index].updatedAt = date
            }
        }
    }

    /// Extracts task title, preset, and optional saved objective from a custom DailyMission row.
    public func focusParameters(
        for mission: DailyMission,
        savedTasks: [StudyTask]
    ) -> (title: String, preset: SessionPreset, objective: String?) {
        var cleanTitle = mission.title.trimmingCharacters(in: .whitespacesAndNewlines)
        var detectedPreset: SessionPreset = .medium

        for preset in SessionPreset.allCases {
            let suffix = " (\(preset.title))"
            if cleanTitle.hasSuffix(suffix) {
                cleanTitle.removeLast(suffix.count)
                detectedPreset = preset
                break
            }
        }

        let matchedTask = savedTasks.first {
            $0.title.caseInsensitiveCompare(cleanTitle) == .orderedSame
        }
        return (
            title: matchedTask?.title ?? cleanTitle,
            preset: matchedTask?.defaultPreset ?? detectedPreset,
            objective: matchedTask?.defaultObjective
        )
    }

    /// Records an anti-doomscrolling intervention ("I want to scroll") and whether the user chose to return to studying.
    public func recordIntervention(
        in snapshot: inout SharedStateSnapshot,
        returnedToStudy: Bool,
        at now: Date = Date(),
        calendar: Calendar = .current
    ) {
        if var active = snapshot.activeSession, active.isEnforcingBlock {
            active.interventionsCount += 1
            if returnedToStudy {
                active.interventionsReturnedToStudy += 1
            }
            active.updatedAt = now
            snapshot.activeSession = active
        }

        if returnedToStudy {
            let key = DailyStatistics.dateKey(for: now, calendar: calendar)
            var stat = snapshot.dailyStats[key] ?? DailyStatistics(dateKey: key)
            stat.interventionsCompleted += 1
            stat.updatedAt = now
            snapshot.dailyStats[key] = stat
        }
    }

    /// Increments blocked attempt counters on both daily stats and active session.
    public func recordBlockedAttempt(in snapshot: inout SharedStateSnapshot, at now: Date = Date(), calendar: Calendar = .current) {
        let key = DailyStatistics.dateKey(for: now, calendar: calendar)
        var stat = snapshot.dailyStats[key] ?? DailyStatistics(dateKey: key)
        stat.blockedAttempts += 1
        stat.updatedAt = now
        snapshot.dailyStats[key] = stat

        if var active = snapshot.activeSession, active.isEnforcingBlock {
            active.blockedAttemptsDuringSession += 1
            active.updatedAt = now
            snapshot.activeSession = active
        }
    }

    /// Returns whether a temporary earned Scroll Pass is currently active.
    public func isScrollPassActive(in snapshot: SharedStateSnapshot, at now: Date = Date()) -> Bool {
        guard let expiresAt = snapshot.scrollPassExpiresAt else { return false }
        return now < expiresAt
    }

    /// Remaining seconds on an active temporary Scroll Pass, or `0` if inactive/expired.
    public func scrollPassRemainingSeconds(in snapshot: SharedStateSnapshot, at now: Date = Date()) -> TimeInterval {
        guard let expiresAt = snapshot.scrollPassExpiresAt else { return 0 }
        return max(0, expiresAt.timeIntervalSince(now))
    }

    /// Grants a temporary Scroll Pass (default 5 minutes) after completing a focus challenge, unless Strict Mode locks early exit.
    @discardableResult
    public func grantScrollPass(
        in snapshot: inout SharedStateSnapshot,
        minutes: Int = 5,
        at now: Date = Date(),
        calendar: Calendar = .current
    ) throws -> Date {
        reconcile(snapshot: &snapshot, at: now)

        if let session = snapshot.activeSession,
           session.isEnforcingBlock,
           let unlock = session.strictUnlockDate,
           now < unlock {
            throw FocusSessionError.lockedByStrictMode(unlockDate: unlock)
        }

        let duration = TimeInterval(max(1, minutes) * 60)
        let expiresAt = now.addingTimeInterval(duration)
        snapshot.scrollPassExpiresAt = expiresAt
        snapshot.pendingChallengeTriggeredAt = nil
        snapshot.pendingChallengeAppName = nil
        recordIntervention(in: &snapshot, returnedToStudy: false, at: now, calendar: calendar)
        return expiresAt
    }

    /// Marks that a blocked app triggered a challenge so reopening ScrollBreak opens the German exercise automatically.
    public func markPendingChallenge(
        in snapshot: inout SharedStateSnapshot,
        appName: String? = nil,
        at now: Date = Date()
    ) {
        snapshot.pendingChallengeTriggeredAt = now
        if let appName {
            let trimmed = appName.trimmingCharacters(in: .whitespacesAndNewlines)
            snapshot.pendingChallengeAppName = trimmed.isEmpty ? nil : trimmed
        }
    }

    /// Returns the pending blocked app name if triggered within `maxAgeSeconds`, clearing the pending trigger.
    public func consumePendingChallenge(
        in snapshot: inout SharedStateSnapshot,
        maxAgeSeconds: TimeInterval = 25,
        at now: Date = Date()
    ) -> String? {
        defer {
            snapshot.pendingChallengeTriggeredAt = nil
            snapshot.pendingChallengeAppName = nil
        }
        guard let triggeredAt = snapshot.pendingChallengeTriggeredAt else { return nil }
        let age = now.timeIntervalSince(triggeredAt)
        guard age >= -2 && age <= maxAgeSeconds else { return nil }
        return snapshot.pendingChallengeAppName ?? "Blocked App"
    }

    /// Determines whether blocking is currently enforced by either a manual session or an active schedule.
    public func isBlockingCurrentlyActive(in snapshot: SharedStateSnapshot, at now: Date = Date(), calendar: Calendar = .current) -> Bool {
        if isScrollPassActive(in: snapshot, at: now) {
            return false
        }
        if let active = snapshot.activeSession, active.isEnforcingBlock, active.remainingSeconds(at: now) > 0 {
            return true
        }
        return !scheduleEvaluator.activeSchedules(in: snapshot.schedules, at: now, calendar: calendar).isEmpty
    }

    /// Determines whether break-exempt apps/sites (such as YouTube) should currently be blocked.
    public func isYouTubeBlockingActive(in snapshot: SharedStateSnapshot, at now: Date = Date(), calendar: Calendar = .current) -> Bool {
        var mutable = snapshot
        reconcile(snapshot: &mutable, at: now)
        if isScrollPassActive(in: mutable, at: now) {
            return false
        }
        if mutable.activeSession?.status == .onBreak {
            return false
        }
        let youtubeRuleEnabled = mutable.blockedDomains.contains { $0.isEnabled && $0.allowDuringBreak }
        guard youtubeRuleEnabled else { return false }
        return isBlockingCurrentlyActive(in: mutable, at: now, calendar: calendar)
    }

    /// Builds a browser extension payload reflecting the current state at `now`.
    public func browserPayload(for snapshot: SharedStateSnapshot, at now: Date = Date(), calendar: Calendar = .current) -> BrowserBlockingPayload {
        var mutable = snapshot
        reconcile(snapshot: &mutable, at: now)

        let activeSchedules = scheduleEvaluator.activeSchedules(in: mutable.schedules, at: now, calendar: calendar)
        let sessionActive = mutable.activeSession?.isEnforcingBlock == true
        let isOnBreak = mutable.activeSession?.status == .onBreak
        let passActive = isScrollPassActive(in: mutable, at: now)

        let domains = mutable.blockedDomains
            .filter { rule in
                guard rule.isEnabled && rule.isValidHost else { return false }
                return isOnBreak ? !rule.allowDuringBreak : true
            }
            .map(\.domain)

        let isBlocking = !passActive && (sessionActive || !activeSchedules.isEmpty) && !domains.isEmpty

        let reason: String
        if passActive, let passEnds = mutable.scrollPassExpiresAt {
            let mins = max(1, Int(ceil(passEnds.timeIntervalSince(now) / 60)))
            reason = "Scroll Pass Active · \(mins)m left"
        } else if isOnBreak, let session = mutable.activeSession {
            let breakLabel = session.breakReason ?? "Eating / Resting Break"
            reason = "\(breakLabel) · YouTube unlocked"
        } else if sessionActive, let session = mutable.activeSession {
            reason = session.title
        } else if let firstSchedule = activeSchedules.first {
            reason = "Schedule: \(firstSchedule.name)"
        } else {
            reason = "Idle"
        }

        let strictLocked: Bool
        if let session = mutable.activeSession,
           let unlock = session.strictUnlockDate,
           now < unlock {
            strictLocked = true
        } else if activeSchedules.contains(where: { $0.strictMode }) {
            strictLocked = true
        } else {
            strictLocked = false
        }

        let key = DailyStatistics.dateKey(for: now, calendar: calendar)
        let todayStats = mutable.dailyStats[key]

        return BrowserBlockingPayload(
            isBlockingActive: isBlocking,
            reason: reason,
            sessionEndsAt: mutable.activeSession?.targetEndDate,
            strictModeLocked: strictLocked,
            blockedDomains: domains,
            todayBlockedAttempts: todayStats?.blockedAttempts ?? 0,
            todayFocusedMinutes: todayStats?.focusedMinutes ?? 0,
            generatedAt: now
        )
    }

    private func recordSessionOutcome(
        in snapshot: inout SharedStateSnapshot,
        focusedSeconds: TimeInterval,
        completed: Bool,
        date: Date,
        calendar: Calendar = .current
    ) {
        let key = DailyStatistics.dateKey(for: date, calendar: calendar)
        var stat = snapshot.dailyStats[key] ?? DailyStatistics(dateKey: key)
        stat.focusedSeconds += max(0, focusedSeconds)
        if completed {
            stat.completedSessions += 1
        } else {
            stat.cancelledSessions += 1
        }
        stat.updatedAt = date
        snapshot.dailyStats[key] = stat
    }
}
