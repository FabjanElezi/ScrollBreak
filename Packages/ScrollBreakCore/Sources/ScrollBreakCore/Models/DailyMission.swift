import Foundation

public enum DailyMissionKind: String, Codable, Sendable, Equatable {
    case focusMinutes
    case completedSessions
    case customObjective
}

/// A realistic daily study mission tracked alongside focus sessions.
public struct DailyMission: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var title: String
    public var kind: DailyMissionKind
    public var targetValue: Int
    public var manualCompletedDateKey: String?
    public var isEnabled: Bool
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        kind: DailyMissionKind,
        targetValue: Int,
        manualCompletedDateKey: String? = nil,
        isEnabled: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.targetValue = max(1, targetValue)
        self.manualCompletedDateKey = manualCompletedDateKey
        self.isEnabled = isEnabled
        self.updatedAt = updatedAt
    }

    public static func defaultMissions() -> [DailyMission] {
        [
            DailyMission(
                title: "Focus for 60 minutes",
                kind: .focusMinutes,
                targetValue: 60
            ),
            DailyMission(
                title: "Complete 2 study blocks",
                kind: .completedSessions,
                targetValue: 2
            ),
            DailyMission(
                title: "Finish today's primary study objective",
                kind: .customObjective,
                targetValue: 1
            )
        ]
    }
}

/// Computed daily progress snapshot for a single DailyMission.
public struct DailyMissionProgress: Identifiable, Sendable, Equatable {
    public var id: UUID { mission.id }
    public let mission: DailyMission
    public let currentValue: Int
    public let targetValue: Int
    public let isCompleted: Bool

    public var fraction: Double {
        guard targetValue > 0 else { return 0 }
        return min(1.0, max(0.0, Double(currentValue) / Double(targetValue)))
    }
}

/// Evaluates daily mission completion from recorded daily statistics and active elapsed time.
public struct DailyMissionEvaluator: Sendable {
    public init() {}

    public func evaluate(
        missions: [DailyMission],
        snapshot: SharedStateSnapshot,
        at now: Date = Date(),
        calendar: Calendar = .current
    ) -> [DailyMissionProgress] {
        let todayKey = DailyStatistics.dateKey(for: now, calendar: calendar)
        let todayStats = snapshot.dailyStats[todayKey] ?? DailyStatistics(dateKey: todayKey)

        let activeElapsedMinutes: Int
        if let active = snapshot.activeSession, active.isEnforcingBlock {
            activeElapsedMinutes = Int(active.elapsedFocusedSeconds(at: now) / 60)
        } else {
            activeElapsedMinutes = 0
        }

        let totalTodayMinutes = todayStats.focusedMinutes + activeElapsedMinutes

        return missions.filter(\.isEnabled).map { mission in
            let current: Int
            switch mission.kind {
            case .focusMinutes:
                current = totalTodayMinutes
            case .completedSessions:
                current = todayStats.completedSessions
            case .customObjective:
                current = (mission.manualCompletedDateKey == todayKey) ? 1 : 0
            }
            return DailyMissionProgress(
                mission: mission,
                currentValue: current,
                targetValue: mission.targetValue,
                isCompleted: current >= mission.targetValue
            )
        }
    }
}
