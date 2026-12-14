import Foundation
import Testing
@testable import ScrollBreakCore

@Suite("ScheduleEvaluator, Statistics, Domains & Persistence Tests")
struct ScheduleAndSupportTests {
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
        comps.second = 0
        return fixedCalendar.date(from: comps)!
    }

    @Test("Same-day recurring weekday schedule activates and deactivates on boundaries")
    func sameDayScheduleMatching() {
        let evaluator = ScheduleEvaluator()
        // 2026-12-14 is Monday
        let schedule = FocusSchedule(
            name: "Morning Study",
            weekdays: [.monday, .wednesday],
            startTime: ScheduleTime(hour: 9, minute: 0),
            endTime: ScheduleTime(hour: 11, minute: 30),
            isEnabled: true
        )

        let before = makeDate(year: 2026, month: 12, day: 14, hour: 8, minute: 59)
        let atStart = makeDate(year: 2026, month: 12, day: 14, hour: 9, minute: 0)
        let inside = makeDate(year: 2026, month: 12, day: 14, hour: 10, minute: 15)
        let atEnd = makeDate(year: 2026, month: 12, day: 14, hour: 11, minute: 30)
        let wrongDay = makeDate(year: 2026, month: 12, day: 15, hour: 10, minute: 0) // Tuesday

        #expect(!evaluator.isScheduleActive(schedule, at: before, calendar: fixedCalendar))
        #expect(evaluator.isScheduleActive(schedule, at: atStart, calendar: fixedCalendar))
        #expect(evaluator.isScheduleActive(schedule, at: inside, calendar: fixedCalendar))
        #expect(!evaluator.isScheduleActive(schedule, at: atEnd, calendar: fixedCalendar))
        #expect(!evaluator.isScheduleActive(schedule, at: wrongDay, calendar: fixedCalendar))
    }

    @Test("Overnight schedule crossing midnight enforces early next morning")
    func overnightScheduleMatching() {
        let evaluator = ScheduleEvaluator()
        // Friday 22:00 -> Saturday 06:00
        let schedule = FocusSchedule(
            name: "Late Night Guard",
            weekdays: [.friday],
            startTime: ScheduleTime(hour: 22, minute: 0),
            endTime: ScheduleTime(hour: 6, minute: 0),
            isEnabled: true
        )

        // 2026-12-18 is Friday, 2026-12-19 is Saturday
        let fridayNight = makeDate(year: 2026, month: 12, day: 18, hour: 23, minute: 15)
        let saturdayEarly = makeDate(year: 2026, month: 12, day: 19, hour: 3, minute: 45)
        let saturdayMorningAfter = makeDate(year: 2026, month: 12, day: 19, hour: 6, minute: 1)

        #expect(evaluator.isScheduleActive(schedule, at: fridayNight, calendar: fixedCalendar))
        #expect(evaluator.isScheduleActive(schedule, at: saturdayEarly, calendar: fixedCalendar))
        #expect(!evaluator.isScheduleActive(schedule, at: saturdayMorningAfter, calendar: fixedCalendar))
    }

    @Test("Blocked domain rules normalize URLs and match Instagram and TikTok subdomains")
    func domainMatching() {
        let rules = BlockedDomainRule.defaultRules()
        #expect(BlockedDomainRule.normalizeDomain("https://www.Instagram.com/reels/abc") == "www.instagram.com")
        #expect(rules.contains { $0.matches(host: "instagram.com") })
        #expect(rules.contains { $0.matches(host: "www.instagram.com") })
        #expect(rules.contains { $0.matches(host: "m.instagram.com") })
        #expect(rules.contains { $0.matches(host: "tiktok.com") })
        #expect(rules.contains { $0.matches(host: "www.tiktok.com") })
        #expect(rules.contains { $0.matches(host: "vm.tiktok.com") })
        #expect(!rules.contains { $0.matches(host: "developer.apple.com") })
    }

    @Test("StatisticsAggregator rolls up daily and 7-day trend accurately")
    func statisticsRollup() {
        let aggregator = StatisticsAggregator()
        let today = makeDate(year: 2026, month: 12, day: 14, hour: 14, minute: 0)
        let yesterday = fixedCalendar.date(byAdding: .day, value: -1, to: today)!

        var snapshot = SharedStateSnapshot()
        snapshot.preferences.dailyFocusGoalMinutes = 100
        snapshot.dailyStats[DailyStatistics.dateKey(for: today, calendar: fixedCalendar)] = DailyStatistics(
            dateKey: DailyStatistics.dateKey(for: today, calendar: fixedCalendar),
            focusedSeconds: 50 * 60,
            completedSessions: 2,
            blockedAttempts: 4
        )
        snapshot.dailyStats[DailyStatistics.dateKey(for: yesterday, calendar: fixedCalendar)] = DailyStatistics(
            dateKey: DailyStatistics.dateKey(for: yesterday, calendar: fixedCalendar),
            focusedSeconds: 25 * 60,
            completedSessions: 1,
            blockedAttempts: 2
        )

        let summary = aggregator.summarize(snapshot: snapshot, referenceDate: today, calendar: fixedCalendar)
        #expect(summary.todayFocusedMinutes == 50)
        #expect(summary.todayBlockedAttempts == 4)
        #expect(summary.weeklyFocusedMinutes == 75)
        #expect(summary.weeklyBlockedAttempts == 6)
        #expect(summary.weeklyCompletedSessions == 3)
        #expect(summary.dailyGoalProgress == 0.5)
        #expect(summary.weeklyTrend.count == 7)
    }

    @Test("LocalStateStore persists snapshot and records browser/shield attempts")
    func localStateStorePersistence() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScrollBreakTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalStateStore(customDirectoryURL: tempDir)
        let now = makeDate(year: 2026, month: 12, day: 14, hour: 15, minute: 0)

        let updated = store.updateSnapshot(at: now) { snapshot in
            _ = try? FocusSessionEngine().startSession(in: &snapshot, preset: .short, strictMode: false, at: now)
        }
        #expect(updated.activeSession != nil)

        let afterAttempt = store.recordBlockedAttempt(sourceBrowser: .chrome, at: now.addingTimeInterval(30))
        let key = DailyStatistics.dateKey(for: now)
        #expect(afterAttempt.dailyStats[key]?.blockedAttempts == 1)
        #expect(afterAttempt.activeSession?.blockedAttemptsDuringSession == 1)

        let reloaded = store.loadSnapshot()
        #expect(reloaded.activeSession?.id == updated.activeSession?.id)
        #expect(reloaded.lastChromeHeartbeat != nil)
    }
}
