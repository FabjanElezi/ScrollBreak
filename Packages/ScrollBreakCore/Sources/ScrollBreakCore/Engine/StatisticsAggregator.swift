import Foundation

/// Aggregates daily, trailing 7-day, and 84-day heatmap statistics for Dashboard and Analytics screens.
public struct StatisticsAggregator: Sendable {
    public init() {}

    public func summarize(
        snapshot: SharedStateSnapshot,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> StatisticsSummary {
        let todayKey = DailyStatistics.dateKey(for: referenceDate, calendar: calendar)
        let todayStat = snapshot.dailyStats[todayKey] ?? DailyStatistics(dateKey: todayKey)

        let activeElapsedSeconds: TimeInterval
        if let active = snapshot.activeSession, active.isEnforcingBlock {
            activeElapsedSeconds = active.elapsedFocusedSeconds(at: referenceDate)
        } else {
            activeElapsedSeconds = 0
        }

        let todayTotalMinutes = Int((todayStat.focusedSeconds + activeElapsedSeconds) / 60)
        let goalMinutes = max(15, snapshot.preferences.dailyFocusGoalMinutes)
        let goalProgress = min(1.0, Double(todayTotalMinutes) / Double(goalMinutes))

        let dayFormatter = DateFormatter()
        dayFormatter.calendar = calendar
        dayFormatter.dateFormat = "EEE"

        var trend: [WeeklyTrendPoint] = []
        var weeklyFocusedSeconds: TimeInterval = 0
        var weeklyBlocked = 0
        var weeklyCompleted = 0

        for offset in stride(from: 6, through: 0, by: -1) {
            guard let dayDate = calendar.date(byAdding: .day, value: -offset, to: referenceDate) else {
                continue
            }
            let key = DailyStatistics.dateKey(for: dayDate, calendar: calendar)
            let stat = snapshot.dailyStats[key] ?? DailyStatistics(dateKey: key)
            let extraSeconds = (offset == 0) ? activeElapsedSeconds : 0
            let daySeconds = stat.focusedSeconds + extraSeconds

            weeklyFocusedSeconds += daySeconds
            weeklyBlocked += stat.blockedAttempts
            weeklyCompleted += stat.completedSessions

            trend.append(
                WeeklyTrendPoint(
                    dateKey: key,
                    date: dayDate,
                    dayLabel: dayFormatter.string(from: dayDate),
                    focusedMinutes: Int(daySeconds / 60),
                    blockedAttempts: stat.blockedAttempts,
                    completedSessions: stat.completedSessions
                )
            )
        }

        // Build 12-week (84-day) consistency heatmap ending today.
        var heatmap: [HeatmapDay] = []
        for offset in stride(from: 83, through: 0, by: -1) {
            guard let dayDate = calendar.date(byAdding: .day, value: -offset, to: referenceDate) else {
                continue
            }
            let key = DailyStatistics.dateKey(for: dayDate, calendar: calendar)
            let stat = snapshot.dailyStats[key] ?? DailyStatistics(dateKey: key)
            let extraSeconds = (offset == 0) ? activeElapsedSeconds : 0
            let mins = Int((stat.focusedSeconds + extraSeconds) / 60)
            heatmap.append(
                HeatmapDay(
                    dateKey: key,
                    date: dayDate,
                    focusedMinutes: mins,
                    completedSessions: stat.completedSessions,
                    blockedAttempts: stat.blockedAttempts,
                    intensityLevel: Self.intensityLevel(for: mins, goalMinutes: goalMinutes)
                )
            )
        }

        let activeLast30 = heatmap.suffix(30).filter { $0.focusedMinutes > 0 || $0.completedSessions > 0 }.count
        let consistency = Self.computeConsistencyDays(heatmap: heatmap)

        return StatisticsSummary(
            todayFocusedMinutes: todayTotalMinutes,
            todayBlockedAttempts: todayStat.blockedAttempts,
            todayCompletedSessions: todayStat.completedSessions,
            todayInterventionsReturned: todayStat.interventionsCompleted,
            weeklyFocusedMinutes: Int(weeklyFocusedSeconds / 60),
            weeklyBlockedAttempts: weeklyBlocked,
            weeklyCompletedSessions: weeklyCompleted,
            dailyGoalProgress: goalProgress,
            weeklyTrend: trend,
            heatmapDays: heatmap,
            activeStudyDaysLast30: activeLast30,
            currentConsistencyDays: consistency
        )
    }

    private static func intensityLevel(for focusedMinutes: Int, goalMinutes: Int) -> Int {
        guard focusedMinutes > 0 else { return 0 }
        let ratio = Double(focusedMinutes) / Double(max(30, goalMinutes))
        switch ratio {
        case ..<0.25: return 1
        case ..<0.60: return 2
        case ..<1.00: return 3
        default: return 4
        }
    }

    private static func computeConsistencyDays(heatmap: [HeatmapDay]) -> Int {
        var streak = 0
        for (idx, day) in heatmap.reversed().enumerated() {
            let hasActivity = day.focusedMinutes > 0 || day.completedSessions > 0
            if hasActivity {
                streak += 1
            } else if idx == 0 {
                // Allow today to still be in progress without breaking yesterday's streak
                continue
            } else {
                break
            }
        }
        return streak
    }
}
