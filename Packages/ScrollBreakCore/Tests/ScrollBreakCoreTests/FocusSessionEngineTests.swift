import Foundation
import Testing
@testable import ScrollBreakCore

@Suite("FocusSessionEngine Tests")
struct FocusSessionEngineTests {
    let engine = FocusSessionEngine()

    @Test("Start 25, 50, and 90-minute sessions and compute remaining time")
    func startSessionPresets() throws {
        for preset in SessionPreset.allCases {
            var snapshot = SharedStateSnapshot()
            let start = Date(timeIntervalSince1970: 1_700_000_000)
            let session = try engine.startSession(in: &snapshot, preset: preset, strictMode: false, at: start)

            #expect(session.plannedDurationSeconds == Double(preset.minutes * 60))
            #expect(session.isEnforcingBlock)
            #expect(session.remainingSeconds(at: start.addingTimeInterval(60)) == Double(preset.minutes * 60 - 60))
        }
    }

    @Test("Cannot start a second session while one is active")
    func preventConcurrentSessions() throws {
        var snapshot = SharedStateSnapshot()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        _ = try engine.startSession(in: &snapshot, preset: .short, strictMode: false, at: start)

        #expect(throws: FocusSessionError.sessionAlreadyActive) {
            try engine.startSession(in: &snapshot, preset: .medium, strictMode: false, at: start.addingTimeInterval(10))
        }
    }

    @Test("Pausing and resuming shifts target end date and preserves focused duration")
    func pauseAndResume() throws {
        var snapshot = SharedStateSnapshot()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        _ = try engine.startSession(in: &snapshot, preset: .short, strictMode: false, at: start)

        let pauseTime = start.addingTimeInterval(300) // 5 min elapsed
        try engine.pauseSession(in: &snapshot, at: pauseTime)
        #expect(snapshot.activeSession?.status == .paused)
        #expect(snapshot.activeSession?.isEnforcingBlock == true)
        #expect(snapshot.activeSession?.remainingSeconds(at: pauseTime.addingTimeInterval(120)) == 1200)

        let resumeTime = pauseTime.addingTimeInterval(600) // paused for 10 min
        try engine.resumeSession(in: &snapshot, at: resumeTime)
        #expect(snapshot.activeSession?.status == .active)
        #expect(snapshot.activeSession?.targetEndDate == start.addingTimeInterval(1500 + 600))
    }

    @Test("Reconcile completes expired active session and credits DailyStatistics")
    func reconcileCompletionAfterBackground() throws {
        var snapshot = SharedStateSnapshot()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        _ = try engine.startSession(in: &snapshot, preset: .short, strictMode: false, at: start)

        let afterEnd = start.addingTimeInterval(25 * 60 + 30)
        let completed = engine.reconcile(snapshot: &snapshot, at: afterEnd)

        #expect(completed?.status == .completed)
        #expect(snapshot.activeSession == nil)
        #expect(snapshot.sessionHistory.count == 1)

        let key = DailyStatistics.dateKey(for: start.addingTimeInterval(25 * 60))
        let stats = snapshot.dailyStats[key]
        #expect(stats?.completedSessions == 1)
        #expect(stats?.focusedMinutes == 25)
    }

    @Test("Anti-impulse 5-minute cooldown blocks immediate cancellation")
    func cooldownAntiImpulseFlow() throws {
        var snapshot = SharedStateSnapshot()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        _ = try engine.startSession(in: &snapshot, preset: .medium, strictMode: false, at: start)

        let attempt1 = start.addingTimeInterval(120)
        #expect(throws: FocusSessionError.cooldownRequired) {
            try engine.confirmEarlyEnd(in: &snapshot, at: attempt1)
        }

        let eval = try engine.requestEarlyEndCooldown(in: &snapshot, at: attempt1)
        guard case .cooldownInProgress(let expiresAt, let remaining) = eval else {
            Issue.record("Expected cooldownInProgress")
            return
        }
        #expect(remaining == 300)

        // Trying to confirm 1 minute later still throws
        #expect(throws: FocusSessionError.cooldownStillActive(expiresAt: expiresAt)) {
            try engine.confirmEarlyEnd(in: &snapshot, at: attempt1.addingTimeInterval(60))
        }

        // Confirming after 5 minutes succeeds
        let cancelled = try engine.confirmEarlyEnd(in: &snapshot, at: attempt1.addingTimeInterval(301))
        #expect(cancelled.status == .cancelled)
        #expect(snapshot.activeSession == nil)
    }

    @Test("Strict Mode blocks even starting cooldown during commitment period")
    func strictModeLock() throws {
        var snapshot = SharedStateSnapshot()
        snapshot.preferences.strictModeCommitmentMinutes = 20
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let session = try engine.startSession(in: &snapshot, preset: .medium, strictMode: true, at: start)

        let unlockDate = try #require(session.strictUnlockDate)
        #expect(throws: FocusSessionError.lockedByStrictMode(unlockDate: unlockDate)) {
            try engine.requestEarlyEndCooldown(in: &snapshot, at: start.addingTimeInterval(300))
        }

        // After strict commitment passes, cooldown can start
        let eval = try engine.requestEarlyEndCooldown(in: &snapshot, at: start.addingTimeInterval(21 * 60))
        if case .cooldownInProgress = eval {
            #expect(true)
        } else {
            Issue.record("Expected cooldownInProgress after strict commitment expires")
        }
    }

    @Test("Break mode unlocks YouTube while keeping Instagram and TikTok blocked, and auto-resumes")
    func eatingBreakUnlocksYouTubeAndAutoResumes() throws {
        var snapshot = SharedStateSnapshot()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        _ = try engine.startSession(in: &snapshot, preset: .medium, strictMode: false, at: start)

        // While focusing, YouTube is blocked alongside Instagram and TikTok.
        let focusPayload = engine.browserPayload(for: snapshot, at: start.addingTimeInterval(60))
        #expect(focusPayload.isBlockingActive)
        #expect(focusPayload.blockedDomains.contains("youtube.com"))
        #expect(focusPayload.blockedDomains.contains("instagram.com"))
        #expect(engine.isYouTubeBlockingActive(in: snapshot, at: start.addingTimeInterval(60)))

        // Start a 15-minute eating break after 10 minutes of focus.
        let breakStart = start.addingTimeInterval(10 * 60)
        try engine.startBreak(in: &snapshot, minutes: 15, reason: "Eating Break", at: breakStart)

        let breakPayload = engine.browserPayload(for: snapshot, at: breakStart.addingTimeInterval(60))
        #expect(breakPayload.isBlockingActive)
        #expect(!breakPayload.blockedDomains.contains("youtube.com"))
        #expect(!breakPayload.blockedDomains.contains("youtu.be"))
        #expect(breakPayload.blockedDomains.contains("instagram.com"))
        #expect(breakPayload.blockedDomains.contains("tiktok.com"))
        #expect(!engine.isYouTubeBlockingActive(in: snapshot, at: breakStart.addingTimeInterval(60)))

        // Reconciling after the 15-minute break ends automatically resumes focus & re-blocks YouTube.
        let afterBreak = breakStart.addingTimeInterval(16 * 60)
        engine.reconcile(snapshot: &snapshot, at: afterBreak)
        #expect(snapshot.activeSession?.status == .active)
        #expect(engine.isYouTubeBlockingActive(in: snapshot, at: afterBreak))
        let resumedRemaining = snapshot.activeSession?.remainingSeconds(at: afterBreak) ?? 0
        #expect(Int(resumedRemaining) == 39 * 60)
    }
}
