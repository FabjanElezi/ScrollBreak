import Foundation
import Testing
@testable import ScrollBreakCore

@Suite("German Challenge & Scroll Pass Tests")
struct GermanChallengeTests {
    private let engine = FocusSessionEngine()

    @Test("Generator returns requested unique questions with 4 shuffled options containing correct answer")
    func generatorCreatesValidQuestionSet() {
        let questions = GermanChallengeGenerator.generateSet(count: 5)
        #expect(questions.count == 5)
        #expect(Set(questions.map(\.id)).count == 5)

        for question in questions {
            #expect(question.options.count == 4)
            #expect(question.options.contains(question.correctAnswer))
            #expect(!question.prompt.isEmpty)
        }
    }

    @Test("All entries in question bank have unique IDs and valid answers")
    func questionBankIntegrity() {
        let bank = GermanChallengeGenerator.questionBank
        #expect(bank.count >= 40)
        #expect(Set(bank.map(\.id)).count == bank.count)

        for q in bank {
            #expect(q.options.contains(q.correctAnswer))
            #expect(Set(q.options).count == q.options.count)
        }
    }

    @Test("Granting a 5-minute scroll pass temporarily disables blocking and restores it upon expiration")
    func scrollPassTemporarilyPausesBlockingAndExpires() throws {
        var snapshot = SharedStateSnapshot(schedules: [])
        let start = Date(timeIntervalSince1970: 1_700_000_000)

        _ = try engine.startSession(in: &snapshot, preset: .medium, strictMode: false, at: start)
        #expect(engine.isBlockingCurrentlyActive(in: snapshot, at: start) == true)
        #expect(engine.isYouTubeBlockingActive(in: snapshot, at: start) == true)
        #expect(engine.browserPayload(for: snapshot, at: start).isBlockingActive == true)

        let grantTime = start.addingTimeInterval(120)
        let expiresAt = try engine.grantScrollPass(in: &snapshot, minutes: 5, at: grantTime)
        #expect(expiresAt == grantTime.addingTimeInterval(300))

        let duringPass = grantTime.addingTimeInterval(60)
        #expect(engine.isScrollPassActive(in: snapshot, at: duringPass) == true)
        #expect(Int(engine.scrollPassRemainingSeconds(in: snapshot, at: duringPass)) == 240)
        #expect(engine.isBlockingCurrentlyActive(in: snapshot, at: duringPass) == false)
        #expect(engine.isYouTubeBlockingActive(in: snapshot, at: duringPass) == false)

        let duringPayload = engine.browserPayload(for: snapshot, at: duringPass)
        #expect(duringPayload.isBlockingActive == false)
        #expect(duringPayload.reason.contains("Scroll Pass"))

        // Once 5 minutes have elapsed, reconcile clears scrollPassExpiresAt and blocking resumes automatically.
        let afterPass = grantTime.addingTimeInterval(301)
        engine.reconcile(snapshot: &snapshot, at: afterPass)
        #expect(snapshot.scrollPassExpiresAt == nil)
        #expect(engine.isScrollPassActive(in: snapshot, at: afterPass) == false)
        #expect(engine.isBlockingCurrentlyActive(in: snapshot, at: afterPass) == true)
        #expect(engine.browserPayload(for: snapshot, at: afterPass).isBlockingActive == true)
    }

    @Test("Strict Mode prevents unlocking a scroll pass until the commitment period finishes")
    func strictModeBlocksScrollPass() throws {
        var snapshot = SharedStateSnapshot(schedules: [])
        let start = Date(timeIntervalSince1970: 1_700_000_000)

        _ = try engine.startSession(in: &snapshot, preset: .medium, strictMode: true, at: start)

        #expect(throws: FocusSessionError.self) {
            _ = try engine.grantScrollPass(in: &snapshot, minutes: 5, at: start.addingTimeInterval(60))
        }
        #expect(engine.isBlockingCurrentlyActive(in: snapshot, at: start.addingTimeInterval(60)) == true)
    }

    @Test("Pending challenge can be marked and consumed within freshness window")
    func pendingChallengeConsumeLifecycle() {
        var snapshot = SharedStateSnapshot(schedules: [])
        let triggerTime = Date(timeIntervalSince1970: 1_700_000_000)

        engine.markPendingChallenge(in: &snapshot, appName: "TikTok", at: triggerTime)
        #expect(snapshot.pendingChallengeAppName == "TikTok")

        let consumed = engine.consumePendingChallenge(
            in: &snapshot,
            maxAgeSeconds: 25,
            at: triggerTime.addingTimeInterval(5)
        )
        #expect(consumed == "TikTok")
        #expect(snapshot.pendingChallengeTriggeredAt == nil)
        #expect(snapshot.pendingChallengeAppName == nil)

        // Stale pending trigger (> 25s old) returns nil
        engine.markPendingChallenge(in: &snapshot, appName: "Instagram", at: triggerTime)
        let stale = engine.consumePendingChallenge(
            in: &snapshot,
            maxAgeSeconds: 25,
            at: triggerTime.addingTimeInterval(40)
        )
        #expect(stale == nil)
    }
}
