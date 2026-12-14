import Foundation
import Testing
@testable import ScrollBreakCore

@Suite("Focus Ritual, Daily Missions, Intervention & Heatmap Tests")
struct ProductEvolutionTests {
    var fixedCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    func makeDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        return fixedCalendar.date(from: comps)!
    }

    @Test("Start session with Focus Ritual task and objective preserves metadata")
    func startSessionWithRitual() throws {
        var snapshot = SharedStateSnapshot()
        let start = makeDate(year: 2026, month: 12, day: 14, hour: 10, minute: 0)
        let session = try FocusSessionEngine().startSession(
            in: &snapshot,
            preset: .medium,
            taskTitle: "Algorithms Exam Prep",
            objective: "Finish dynamic programming problems",
            strictMode: false,
            at: start
        )

        #expect(session.title == "Algorithms Exam Prep")
        #expect(session.taskTitle == "Algorithms Exam Prep")
        #expect(session.objective == "Finish dynamic programming problems")
    }

    @Test("Recording anti-doomscrolling intervention updates session and daily stats")
    func recordIntervention() throws {
        var snapshot = SharedStateSnapshot()
        let start = makeDate(year: 2026, month: 12, day: 14, hour: 11, minute: 0)
        let engine = FocusSessionEngine()
        _ = try engine.startSession(in: &snapshot, preset: .short, strictMode: false, at: start)

        engine.recordIntervention(in: &snapshot, returnedToStudy: true, at: start.addingTimeInterval(300), calendar: fixedCalendar)
        #expect(snapshot.activeSession?.interventionsCount == 1)
        #expect(snapshot.activeSession?.interventionsReturnedToStudy == 1)

        let key = DailyStatistics.dateKey(for: start, calendar: fixedCalendar)
        #expect(snapshot.dailyStats[key]?.interventionsCompleted == 1)
    }

    @Test("DailyMissionEvaluator computes focus minutes, session count, and custom objective progress")
    func dailyMissionsEvaluation() {
        let today = makeDate(year: 2026, month: 12, day: 14, hour: 15, minute: 0)
        let key = DailyStatistics.dateKey(for: today, calendar: fixedCalendar)

        var snapshot = SharedStateSnapshot()
        snapshot.dailyStats[key] = DailyStatistics(
            dateKey: key,
            focusedSeconds: 65 * 60,
            completedSessions: 2,
            blockedAttempts: 3
        )
        snapshot.dailyMissions[2].manualCompletedDateKey = key

        let results = DailyMissionEvaluator().evaluate(
            missions: snapshot.dailyMissions,
            snapshot: snapshot,
            at: today,
            calendar: fixedCalendar
        )

        #expect(results.count == 3)
        let allCompleted = results.allSatisfy { $0.isCompleted }
        #expect(allCompleted)
    }

    @Test("StatisticsAggregator builds 84-day heatmap and consistency count")
    func heatmapAndConsistency() {
        let today = makeDate(year: 2026, month: 12, day: 14, hour: 16, minute: 0)
        let yesterday = fixedCalendar.date(byAdding: .day, value: -1, to: today)!
        let twoDaysAgo = fixedCalendar.date(byAdding: .day, value: -2, to: today)!

        var snapshot = SharedStateSnapshot()
        snapshot.preferences.dailyFocusGoalMinutes = 100
        snapshot.dailyStats[DailyStatistics.dateKey(for: yesterday, calendar: fixedCalendar)] = DailyStatistics(
            dateKey: DailyStatistics.dateKey(for: yesterday, calendar: fixedCalendar),
            focusedSeconds: 50 * 60,
            completedSessions: 1
        )
        snapshot.dailyStats[DailyStatistics.dateKey(for: twoDaysAgo, calendar: fixedCalendar)] = DailyStatistics(
            dateKey: DailyStatistics.dateKey(for: twoDaysAgo, calendar: fixedCalendar),
            focusedSeconds: 120 * 60,
            completedSessions: 2
        )

        let summary = StatisticsAggregator().summarize(snapshot: snapshot, referenceDate: today, calendar: fixedCalendar)
        #expect(summary.heatmapDays.count == 84)
        #expect(summary.activeStudyDaysLast30 == 2)
        #expect(summary.currentConsistencyDays == 2)
        #expect(summary.heatmapDays[82].intensityLevel == 2) // 50/100 = 0.5 -> level 2
        #expect(summary.heatmapDays[81].intensityLevel == 4) // 120/100 >= 1.0 -> level 4
    }

    @Test("Starting focus from custom mission matches task preset and marks completion on finish")
    func missionToFocusRoundTrip() throws {
        let start = makeDate(year: 2026, month: 12, day: 14, hour: 10, minute: 0)
        var snapshot = SharedStateSnapshot()
        let studyTask = StudyTask(
            title: "Schichtblick Case",
            defaultPreset: .deep,
            defaultObjective: "Finish strategic analysis"
        )
        let mission = DailyMission(
            title: "Schichtblick Case (90 min)",
            kind: .customObjective,
            targetValue: 1
        )
        snapshot.studyTasks.append(studyTask)
        snapshot.dailyMissions.append(mission)

        let engine = FocusSessionEngine()
        let params = engine.focusParameters(for: mission, savedTasks: snapshot.studyTasks)
        #expect(params.title == "Schichtblick Case")
        #expect(params.preset == .deep)
        #expect(params.objective == "Finish strategic analysis")

        _ = try engine.startSession(
            in: &snapshot,
            preset: params.preset,
            title: params.title,
            taskTitle: params.title,
            objective: params.objective,
            strictMode: false,
            at: start
        )
        let finished = engine.reconcile(snapshot: &snapshot, at: start.addingTimeInterval(95 * 60))
        #expect(finished?.status == .completed)
        let updatedMission = snapshot.dailyMissions.first(where: { $0.id == mission.id })
        #expect(updatedMission?.manualCompletedDateKey == DailyStatistics.dateKey(for: start.addingTimeInterval(90 * 60)))
    }
}
