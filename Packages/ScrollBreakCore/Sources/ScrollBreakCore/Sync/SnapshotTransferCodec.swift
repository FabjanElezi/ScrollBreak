import Foundation

/// Portable JSON backup archive for transferring ScrollBreak data between iPhone and Mac
/// without requiring iCloud CloudKit entitlements.
public struct SnapshotBackupDocument: Codable, Sendable, Equatable {
    public var version: Int
    public var exportedAt: Date
    public var schedules: [FocusSchedule]
    public var blockedDomains: [BlockedDomainRule]
    public var studyTasks: [StudyTask]
    public var dailyMissions: [DailyMission]
    public var dailyStats: [String: DailyStatistics]
    public var sessionHistory: [FocusSession]
    public var preferences: ScrollBreakPreferences

    public init(
        version: Int = 1,
        exportedAt: Date = Date(),
        from snapshot: SharedStateSnapshot
    ) {
        self.version = version
        self.exportedAt = exportedAt
        self.schedules = snapshot.schedules
        self.blockedDomains = snapshot.blockedDomains
        self.studyTasks = snapshot.studyTasks
        self.dailyMissions = snapshot.dailyMissions
        self.dailyStats = snapshot.dailyStats
        self.sessionHistory = snapshot.sessionHistory
        self.preferences = snapshot.preferences
    }
}

public enum SnapshotTransferError: LocalizedError {
    case emptyArchive
    case unsupportedVersion(Int)

    public var errorDescription: String? {
        switch self {
        case .emptyArchive:
            return "The selected backup file is empty."
        case .unsupportedVersion(let version):
            return "Unsupported ScrollBreak backup version (\(version))."
        }
    }
}

/// Encodes and non-destructively merges ScrollBreak JSON backup archives across devices.
public struct SnapshotTransferCodec: Sendable {
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec
    }

    public func exportJSON(from snapshot: SharedStateSnapshot, at now: Date = Date()) throws -> Data {
        let document = SnapshotBackupDocument(exportedAt: now, from: snapshot)
        return try encoder.encode(document)
    }

    public func decodeDocument(from data: Data) throws -> SnapshotBackupDocument {
        guard !data.isEmpty else {
            throw SnapshotTransferError.emptyArchive
        }
        let doc = try decoder.decode(SnapshotBackupDocument.self, from: data)
        guard doc.version == 1 else {
            throw SnapshotTransferError.unsupportedVersion(doc.version)
        }
        return doc
    }

    public func mergeBackupData(
        _ data: Data,
        into current: SharedStateSnapshot,
        at now: Date = Date()
    ) throws -> SharedStateSnapshot {
        let doc = try decodeDocument(from: data)
        var merged = current

        // 1. Schedules: merge by UUID, preferring newer updatedAt.
        var scheduleMap = Dictionary(uniqueKeysWithValues: merged.schedules.map { ($0.id, $0) })
        for incoming in doc.schedules {
            if let existing = scheduleMap[incoming.id] {
                if incoming.updatedAt >= existing.updatedAt {
                    scheduleMap[incoming.id] = incoming
                }
            } else {
                scheduleMap[incoming.id] = incoming
            }
        }
        merged.schedules = scheduleMap.values.sorted {
            ($0.startTime.hour, $0.startTime.minute, $0.name) < ($1.startTime.hour, $1.startTime.minute, $1.name)
        }

        // 2. Blocked domains: merge newly added domains while keeping local toggle state for existing ones.
        var domainMap = Dictionary(uniqueKeysWithValues: merged.blockedDomains.map { ($0.domain.lowercased(), $0) })
        for incoming in doc.blockedDomains {
            let key = incoming.domain.lowercased()
            if domainMap[key] == nil {
                domainMap[key] = incoming
            }
        }
        merged.blockedDomains = Array(domainMap.values).sorted { $0.domain < $1.domain }

        // 3. Study tasks: deduplicate by case-insensitive title or UUID, preferring newer updatedAt.
        for incoming in doc.studyTasks {
            if let idx = merged.studyTasks.firstIndex(where: {
                $0.id == incoming.id || $0.title.caseInsensitiveCompare(incoming.title) == .orderedSame
            }) {
                if incoming.updatedAt >= merged.studyTasks[idx].updatedAt {
                    merged.studyTasks[idx] = incoming
                }
            } else {
                merged.studyTasks.append(incoming)
            }
        }

        // 4. Daily missions: merge by UUID or case-insensitive title.
        for incoming in doc.dailyMissions {
            if let idx = merged.dailyMissions.firstIndex(where: {
                $0.id == incoming.id || $0.title.caseInsensitiveCompare(incoming.title) == .orderedSame
            }) {
                if incoming.updatedAt >= merged.dailyMissions[idx].updatedAt {
                    merged.dailyMissions[idx] = incoming
                }
            } else {
                merged.dailyMissions.append(incoming)
            }
        }

        // 5. Daily stats: preserve maximum observed focus, sessions, and blocked attempts per day.
        for (dateKey, incoming) in doc.dailyStats {
            if var existing = merged.dailyStats[dateKey] {
                existing.focusedSeconds = max(existing.focusedSeconds, incoming.focusedSeconds)
                existing.completedSessions = max(existing.completedSessions, incoming.completedSessions)
                existing.blockedAttempts = max(existing.blockedAttempts, incoming.blockedAttempts)
                existing.interventionsCompleted = max(existing.interventionsCompleted, incoming.interventionsCompleted)
                existing.updatedAt = max(existing.updatedAt, incoming.updatedAt)
                merged.dailyStats[dateKey] = existing
            } else {
                merged.dailyStats[dateKey] = incoming
            }
        }

        // 6. Session history: union by UUID sorted newest first.
        var historyMap = Dictionary(uniqueKeysWithValues: merged.sessionHistory.map { ($0.id, $0) })
        for session in doc.sessionHistory where historyMap[session.id] == nil {
            historyMap[session.id] = session
        }
        merged.sessionHistory = historyMap.values.sorted { $0.startedAt > $1.startedAt }

        // 7. Preferences: keep newer updatedAt.
        if doc.preferences.updatedAt >= merged.preferences.updatedAt {
            merged.preferences = doc.preferences
        }

        merged.lastSyncDate = now
        return merged
    }
}
