import Foundation
import Testing
@testable import ScrollBreakCore

@Suite("SnapshotTransferCodec Tests")
struct SnapshotTransferCodecTests {
    @Test("Exports and merges backup across devices without losing local stats or active session")
    func exportAndMergePreservesActiveSessionAndUnionsData() throws {
        let now = Date(timeIntervalSince1970: 1_765_700_000)
        var source = SharedStateSnapshot()
        source.studyTasks = [StudyTask(title: "Distributed Systems", defaultPreset: .deep)]
        source.dailyMissions = [DailyMission(title: "Distributed Systems (90 min)", kind: .customObjective, targetValue: 1)]
        source.dailyStats["2026-12-14"] = DailyStatistics(
            dateKey: "2026-12-14",
            focusedSeconds: 3600,
            completedSessions: 2,
            blockedAttempts: 5
        )

        let codec = SnapshotTransferCodec()
        let json = try codec.exportJSON(from: source, at: now)

        var target = SharedStateSnapshot()
        let active = FocusSession(
            title: "Active iPhone Block",
            plannedDurationSeconds: 1500,
            startedAt: now
        )
        target.activeSession = active
        target.dailyStats["2026-12-14"] = DailyStatistics(
            dateKey: "2026-12-14",
            focusedSeconds: 1500,
            completedSessions: 1,
            blockedAttempts: 9
        )

        let merged = try codec.mergeBackupData(json, into: target, at: now)
        #expect(merged.activeSession?.id == active.id)
        #expect(merged.studyTasks.contains(where: { $0.title == "Distributed Systems" }))
        #expect(merged.dailyMissions.contains(where: { $0.title == "Distributed Systems (90 min)" }))
        #expect(merged.dailyStats["2026-12-14"]?.focusedSeconds == 3600)
        #expect(merged.dailyStats["2026-12-14"]?.blockedAttempts == 9)
    }
}
