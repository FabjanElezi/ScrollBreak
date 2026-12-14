import Foundation

/// Aggregated focus and blocking metrics for a single calendar day.
public struct DailyStatistics: Codable, Sendable, Equatable, Identifiable {
    /// Local calendar key in `yyyy-MM-dd` format.
    public var id: String { dateKey }
    public let dateKey: String
    public var focusedSeconds: TimeInterval
    public var completedSessions: Int
    public var blockedAttempts: Int
    public var cancelledSessions: Int
    public var interventionsCompleted: Int
    public var updatedAt: Date

    public init(
        dateKey: String,
        focusedSeconds: TimeInterval = 0,
        completedSessions: Int = 0,
        blockedAttempts: Int = 0,
        cancelledSessions: Int = 0,
        interventionsCompleted: Int = 0,
        updatedAt: Date = Date()
    ) {
        self.dateKey = dateKey
        self.focusedSeconds = max(0, focusedSeconds)
        self.completedSessions = max(0, completedSessions)
        self.blockedAttempts = max(0, blockedAttempts)
        self.cancelledSessions = max(0, cancelledSessions)
        self.interventionsCompleted = max(0, interventionsCompleted)
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dateKey = try c.decode(String.self, forKey: .dateKey)
        focusedSeconds = try c.decodeIfPresent(TimeInterval.self, forKey: .focusedSeconds) ?? 0
        completedSessions = try c.decodeIfPresent(Int.self, forKey: .completedSessions) ?? 0
        blockedAttempts = try c.decodeIfPresent(Int.self, forKey: .blockedAttempts) ?? 0
        cancelledSessions = try c.decodeIfPresent(Int.self, forKey: .cancelledSessions) ?? 0
        interventionsCompleted = try c.decodeIfPresent(Int.self, forKey: .interventionsCompleted) ?? 0
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    public var focusedMinutes: Int {
        Int(focusedSeconds / 60)
    }

    public static func dateKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 1970
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    public static func date(from dateKey: String, calendar: Calendar = .current) -> Date? {
        let parts = dateKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        return calendar.date(from: comps)
    }
}

/// Data point for rendering 7-day trend charts.
public struct WeeklyTrendPoint: Identifiable, Sendable, Equatable {
    public var id: String { dateKey }
    public let dateKey: String
    public let date: Date
    public let dayLabel: String
    public let focusedMinutes: Int
    public let blockedAttempts: Int
    public let completedSessions: Int
}

/// Single day cell inside the 12-week (84-day) consistency heatmap.
public struct HeatmapDay: Identifiable, Sendable, Equatable {
    public var id: String { dateKey }
    public let dateKey: String
    public let date: Date
    public let focusedMinutes: Int
    public let completedSessions: Int
    public let blockedAttempts: Int
    /// Normalized intensity level 0 (none) through 4 (deep focus day).
    public let intensityLevel: Int
}

/// Rolled-up summary metrics for the Statistics view.
public struct StatisticsSummary: Sendable, Equatable {
    public let todayFocusedMinutes: Int
    public let todayBlockedAttempts: Int
    public let todayCompletedSessions: Int
    public let todayInterventionsReturned: Int
    public let weeklyFocusedMinutes: Int
    public let weeklyBlockedAttempts: Int
    public let weeklyCompletedSessions: Int
    public let dailyGoalProgress: Double
    public let weeklyTrend: [WeeklyTrendPoint]
    public let heatmapDays: [HeatmapDay]
    public let activeStudyDaysLast30: Int
    public let currentConsistencyDays: Int
}
