import Foundation

/// Outcome of evaluating whether an active focus session may be terminated early.
public enum EarlyEndEvaluation: Equatable, Sendable {
    /// Strict Mode is active and the commitment period has not elapsed yet.
    case lockedByStrictMode(unlockDate: Date, remainingSeconds: TimeInterval)
    /// Cooldown is required before ending; user has not requested cooldown yet.
    case requiresCooldownStart(cooldownSeconds: TimeInterval)
    /// Cooldown is currently counting down; early end is not allowed yet.
    case cooldownInProgress(expiresAt: Date, remainingSeconds: TimeInterval)
    /// Cooldown has finished (or cooldown is disabled); explicit confirmation is still required.
    case readyForConfirmedCancellation
}

/// Evaluates anti-impulse rules for session termination and blocking removal.
public struct AntiImpulsePolicy: Sendable {
    public init() {}

    public func evaluateEarlyEnd(for session: FocusSession, at now: Date) -> EarlyEndEvaluation {
        if let strictUnlockDate = session.strictUnlockDate, now < strictUnlockDate {
            return .lockedByStrictMode(
                unlockDate: strictUnlockDate,
                remainingSeconds: max(0, strictUnlockDate.timeIntervalSince(now))
            )
        }

        let cooldownDuration = session.antiImpulse.cooldownDurationSeconds
        guard cooldownDuration > 0 else {
            return .readyForConfirmedCancellation
        }

        if session.status == .cooldownPending, let expiresAt = session.cooldownExpiresAt {
            if now < expiresAt {
                return .cooldownInProgress(
                    expiresAt: expiresAt,
                    remainingSeconds: max(0, expiresAt.timeIntervalSince(now))
                )
            } else {
                return .readyForConfirmedCancellation
            }
        }

        return .requiresCooldownStart(cooldownSeconds: cooldownDuration)
    }
}
