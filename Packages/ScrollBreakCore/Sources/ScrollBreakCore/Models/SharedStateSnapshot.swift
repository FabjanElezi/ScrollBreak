import Foundation

public enum AppearancePreference: String, Codable, CaseIterable, Sendable, Identifiable {
    case dark
    case system
    case light

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dark: return "Dark (Default)"
        case .system: return "Match System"
        case .light: return "Light"
        }
    }
}

/// User-configurable ScrollBreak settings synchronized across devices.
public struct ScrollBreakPreferences: Codable, Sendable, Equatable {
    public var dailyFocusGoalMinutes: Int
    public var defaultSessionPreset: SessionPreset
    public var cooldownEnabled: Bool
    public var cooldownDurationSeconds: TimeInterval
    public var strictModeDefault: Bool
    public var strictModeCommitmentMinutes: Int
    public var notificationsEnabled: Bool
    public var appearance: AppearancePreference
    public var iCloudSyncEnabled: Bool
    public var nearbySyncEnabled: Bool
    public var updatedAt: Date

    public init(
        dailyFocusGoalMinutes: Int = 120,
        defaultSessionPreset: SessionPreset = .medium,
        cooldownEnabled: Bool = true,
        cooldownDurationSeconds: TimeInterval = 300,
        strictModeDefault: Bool = false,
        strictModeCommitmentMinutes: Int = 25,
        notificationsEnabled: Bool = true,
        appearance: AppearancePreference = .dark,
        iCloudSyncEnabled: Bool = true,
        nearbySyncEnabled: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.dailyFocusGoalMinutes = max(15, dailyFocusGoalMinutes)
        self.defaultSessionPreset = defaultSessionPreset
        self.cooldownEnabled = cooldownEnabled
        self.cooldownDurationSeconds = max(0, cooldownDurationSeconds)
        self.strictModeDefault = strictModeDefault
        self.strictModeCommitmentMinutes = max(5, strictModeCommitmentMinutes)
        self.notificationsEnabled = notificationsEnabled
        self.appearance = appearance
        self.iCloudSyncEnabled = iCloudSyncEnabled
        self.nearbySyncEnabled = nearbySyncEnabled
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dailyFocusGoalMinutes = try c.decodeIfPresent(Int.self, forKey: .dailyFocusGoalMinutes) ?? 120
        defaultSessionPreset = try c.decodeIfPresent(SessionPreset.self, forKey: .defaultSessionPreset) ?? .medium
        cooldownEnabled = try c.decodeIfPresent(Bool.self, forKey: .cooldownEnabled) ?? true
        cooldownDurationSeconds = try c.decodeIfPresent(TimeInterval.self, forKey: .cooldownDurationSeconds) ?? 300
        strictModeDefault = try c.decodeIfPresent(Bool.self, forKey: .strictModeDefault) ?? false
        strictModeCommitmentMinutes = try c.decodeIfPresent(Int.self, forKey: .strictModeCommitmentMinutes) ?? 25
        notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        appearance = try c.decodeIfPresent(AppearancePreference.self, forKey: .appearance) ?? .dark
        iCloudSyncEnabled = try c.decodeIfPresent(Bool.self, forKey: .iCloudSyncEnabled) ?? true
        nearbySyncEnabled = try c.decodeIfPresent(Bool.self, forKey: .nearbySyncEnabled) ?? true
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

/// Complete persisted state snapshot shared between app, extensions, and sync.
public struct SharedStateSnapshot: Codable, Sendable, Equatable {
    public var activeSession: FocusSession?
    public var sessionHistory: [FocusSession]
    public var schedules: [FocusSchedule]
    public var blockedDomains: [BlockedDomainRule]
    public var dailyStats: [String: DailyStatistics]
    public var studyTasks: [StudyTask]
    public var dailyMissions: [DailyMission]
    public var preferences: ScrollBreakPreferences
    public var lastChromeHeartbeat: Date?
    public var lastSafariHeartbeat: Date?
    public var lastSyncDate: Date?
    public var didSeedYouTubeRules: Bool
    public var scrollPassExpiresAt: Date?
    public var pendingChallengeTriggeredAt: Date?
    public var pendingChallengeAppName: String?

    public init(
        activeSession: FocusSession? = nil,
        sessionHistory: [FocusSession] = [],
        schedules: [FocusSchedule] = FocusSchedule.defaultStudySchedules(),
        blockedDomains: [BlockedDomainRule] = BlockedDomainRule.defaultRules(),
        dailyStats: [String: DailyStatistics] = [:],
        studyTasks: [StudyTask] = StudyTask.defaultTasks(),
        dailyMissions: [DailyMission] = DailyMission.defaultMissions(),
        preferences: ScrollBreakPreferences = ScrollBreakPreferences(),
        lastChromeHeartbeat: Date? = nil,
        lastSafariHeartbeat: Date? = nil,
        lastSyncDate: Date? = nil,
        didSeedYouTubeRules: Bool = true,
        scrollPassExpiresAt: Date? = nil,
        pendingChallengeTriggeredAt: Date? = nil,
        pendingChallengeAppName: String? = nil
    ) {
        self.activeSession = activeSession
        self.sessionHistory = sessionHistory
        self.schedules = schedules
        self.blockedDomains = blockedDomains
        self.dailyStats = dailyStats
        self.studyTasks = studyTasks
        self.dailyMissions = dailyMissions
        self.preferences = preferences
        self.lastChromeHeartbeat = lastChromeHeartbeat
        self.lastSafariHeartbeat = lastSafariHeartbeat
        self.lastSyncDate = lastSyncDate
        self.didSeedYouTubeRules = didSeedYouTubeRules
        self.scrollPassExpiresAt = scrollPassExpiresAt
        self.pendingChallengeTriggeredAt = pendingChallengeTriggeredAt
        self.pendingChallengeAppName = pendingChallengeAppName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        activeSession = try c.decodeIfPresent(FocusSession.self, forKey: .activeSession)
        sessionHistory = try c.decodeIfPresent([FocusSession].self, forKey: .sessionHistory) ?? []
        schedules = try c.decodeIfPresent([FocusSchedule].self, forKey: .schedules) ?? FocusSchedule.defaultStudySchedules()
        blockedDomains = try c.decodeIfPresent([BlockedDomainRule].self, forKey: .blockedDomains) ?? BlockedDomainRule.defaultRules()
        dailyStats = try c.decodeIfPresent([String: DailyStatistics].self, forKey: .dailyStats) ?? [:]
        studyTasks = try c.decodeIfPresent([StudyTask].self, forKey: .studyTasks) ?? StudyTask.defaultTasks()
        dailyMissions = try c.decodeIfPresent([DailyMission].self, forKey: .dailyMissions) ?? DailyMission.defaultMissions()
        preferences = try c.decodeIfPresent(ScrollBreakPreferences.self, forKey: .preferences) ?? ScrollBreakPreferences()
        lastChromeHeartbeat = try c.decodeIfPresent(Date.self, forKey: .lastChromeHeartbeat)
        lastSafariHeartbeat = try c.decodeIfPresent(Date.self, forKey: .lastSafariHeartbeat)
        lastSyncDate = try c.decodeIfPresent(Date.self, forKey: .lastSyncDate)
        didSeedYouTubeRules = try c.decodeIfPresent(Bool.self, forKey: .didSeedYouTubeRules) ?? false
        scrollPassExpiresAt = try c.decodeIfPresent(Date.self, forKey: .scrollPassExpiresAt)
        pendingChallengeTriggeredAt = try c.decodeIfPresent(Date.self, forKey: .pendingChallengeTriggeredAt)
        pendingChallengeAppName = try c.decodeIfPresent(String.self, forKey: .pendingChallengeAppName)
    }
}

/// Compact JSON payload read by Safari Web Extension handler and Chrome Native Messaging Host.
public struct BrowserBlockingPayload: Codable, Sendable, Equatable {
    public let isBlockingActive: Bool
    public let reason: String
    public let sessionEndsAtISO8601: String?
    public let strictModeLocked: Bool
    public let blockedDomains: [String]
    public let todayBlockedAttempts: Int
    public let todayFocusedMinutes: Int
    public let generatedAtISO8601: String

    public init(
        isBlockingActive: Bool,
        reason: String,
        sessionEndsAt: Date?,
        strictModeLocked: Bool,
        blockedDomains: [String],
        todayBlockedAttempts: Int,
        todayFocusedMinutes: Int,
        generatedAt: Date = Date()
    ) {
        let formatter = ISO8601DateFormatter()
        self.isBlockingActive = isBlockingActive
        self.reason = reason
        self.sessionEndsAtISO8601 = sessionEndsAt.map { formatter.string(from: $0) }
        self.strictModeLocked = strictModeLocked
        self.blockedDomains = blockedDomains
        self.todayBlockedAttempts = todayBlockedAttempts
        self.todayFocusedMinutes = todayFocusedMinutes
        self.generatedAtISO8601 = formatter.string(from: generatedAt)
    }
}
