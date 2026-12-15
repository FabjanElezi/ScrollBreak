import CloudKit
import Foundation
#if os(macOS)
import Security
#endif

public enum CloudSyncState: Equatable, Sendable {
    case idle
    case syncing
    case synced(Date)
    case unavailable(String)
    case failed(String)

    public var summaryText: String {
        switch self {
        case .idle:
            return "Ready for iCloud sync"
        case .syncing:
            return "Syncing with iCloud..."
        case .synced(let date):
            let formatted = DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
            return "Synced at \(formatted)"
        case .unavailable(let reason):
            return reason
        case .failed(let reason):
            return "Sync failed: \(reason)"
        }
    }
}

/// Synchronizes preferences, schedules, blocked domains, and daily statistics via CloudKit private database.
/// Local persistence remains authoritative when offline or when CloudKit entitlements are unavailable.
public actor CloudKitSyncEngine {
    private let containerID: String
    private let recordZone = CKRecordZone(zoneName: "ScrollBreakZone")

    public init(containerID: String = ScrollBreakIdentifiers.cloudKitContainerID) {
        self.containerID = containerID
    }

    /// Checks whether iCloud / CloudKit is currently usable in this build environment.
    public func checkAvailability() async -> CloudSyncState {
        // CloudKit requires the `com.apple.developer.icloud-services` entitlement at runtime.
        // Without a signed provisioning profile, CKContainer calls may raise an Objective-C exception
        // or return `.couldNotDetermine`. Guard with bundle entitlement/availability check when possible.
        guard hasCloudKitEntitlement() else {
            return .unavailable("Local mode (CloudKit entitlement requires Xcode signing)")
        }

        let container = CKContainer(identifier: containerID)
        do {
            let status = try await container.accountStatus()
            switch status {
            case .available:
                return .idle
            case .noAccount:
                return .unavailable("Sign in to iCloud in System/Device Settings to sync")
            case .restricted:
                return .unavailable("iCloud account is restricted")
            case .couldNotDetermine:
                return .unavailable("Could not determine iCloud account status")
            case .temporarilyUnavailable:
                return .unavailable("iCloud temporarily unavailable")
            @unknown default:
                return .unavailable("iCloud unavailable")
            }
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }

    /// Pushes local snapshot data and merges remote records into the returned snapshot.
    public func sync(snapshot: SharedStateSnapshot) async -> (snapshot: SharedStateSnapshot, state: CloudSyncState) {
        guard snapshot.preferences.iCloudSyncEnabled else {
            return (snapshot, .unavailable("iCloud sync disabled in preferences"))
        }

        let availability = await checkAvailability()
        guard case .idle = availability else {
            return (snapshot, availability)
        }

        let container = CKContainer(identifier: containerID)
        let db = container.privateCloudDatabase

        do {
            try await ensureZoneExists(in: db)

            var merged = snapshot
            let remoteRecords = try await fetchAllRecords(in: db)
            merged = merge(local: merged, remoteRecords: remoteRecords)

            let recordsToSave = buildRecords(from: merged)
            if !recordsToSave.isEmpty {
                _ = try await db.modifyRecords(saving: recordsToSave, deleting: [], savePolicy: .changedKeys)
            }

            let now = Date()
            merged.lastSyncDate = now
            return (merged, .synced(now))
        } catch {
            return (snapshot, .failed(error.localizedDescription))
        }
    }

    private func ensureZoneExists(in database: CKDatabase) async throws {
        _ = try await database.modifyRecordZones(saving: [recordZone], deleting: [])
    }

    private func fetchAllRecords(in database: CKDatabase) async throws -> [CKRecord] {
        let query = CKQuery(recordType: "ScrollBreakRecord", predicate: NSPredicate(value: true))
        let result = try await database.records(matching: query, inZoneWith: recordZone.zoneID)
        return result.matchResults.compactMap { _, itemResult in
            try? itemResult.get()
        }
    }

    private func buildRecords(from snapshot: SharedStateSnapshot) -> [CKRecord] {
        var records: [CKRecord] = []
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        if let active = snapshot.activeSession,
           let data = try? encoder.encode(active) {
            let record = CKRecord(recordType: "ScrollBreakRecord", recordID: CKRecord.ID(recordName: "activeSession", zoneID: recordZone.zoneID))
            record["kind"] = "activeSession"
            record["payload"] = data
            record["updatedAt"] = active.updatedAt
            records.append(record)
        }

        if let prefData = try? encoder.encode(snapshot.preferences) {
            let record = CKRecord(recordType: "ScrollBreakRecord", recordID: CKRecord.ID(recordName: "preferences", zoneID: recordZone.zoneID))
            record["kind"] = "preferences"
            record["payload"] = prefData
            record["updatedAt"] = snapshot.preferences.updatedAt
            records.append(record)
        }

        for schedule in snapshot.schedules {
            if let data = try? encoder.encode(schedule) {
                let record = CKRecord(recordType: "ScrollBreakRecord", recordID: CKRecord.ID(recordName: "schedule-\(schedule.id.uuidString)", zoneID: recordZone.zoneID))
                record["kind"] = "schedule"
                record["payload"] = data
                record["updatedAt"] = schedule.updatedAt
                records.append(record)
            }
        }

        for stat in snapshot.dailyStats.values {
            if let data = try? encoder.encode(stat) {
                let record = CKRecord(recordType: "ScrollBreakRecord", recordID: CKRecord.ID(recordName: "stat-\(stat.dateKey)", zoneID: recordZone.zoneID))
                record["kind"] = "dailyStat"
                record["payload"] = data
                record["updatedAt"] = stat.updatedAt
                records.append(record)
            }
        }

        return records
    }

    private func merge(local: SharedStateSnapshot, remoteRecords: [CKRecord]) -> SharedStateSnapshot {
        var merged = local
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        for record in remoteRecords {
            guard let kind = record["kind"] as? String,
                  let payload = record["payload"] as? Data else {
                continue
            }

            switch kind {
            case "activeSession":
                if let remoteActive = try? decoder.decode(FocusSession.self, from: payload) {
                    let temp = PeerSyncPayload(
                        senderDeviceID: "cloudkit",
                        senderDeviceName: "iCloud",
                        sentAt: remoteActive.updatedAt,
                        from: SharedStateSnapshot(activeSession: remoteActive)
                    )
                    merged = PeerSyncMerger().merge(payload: temp, into: merged).snapshot
                }
            case "preferences":
                if let remotePrefs = try? decoder.decode(ScrollBreakPreferences.self, from: payload),
                   remotePrefs.updatedAt > merged.preferences.updatedAt {
                    merged.preferences = remotePrefs
                }
            case "schedule":
                if let remoteSchedule = try? decoder.decode(FocusSchedule.self, from: payload) {
                    if let idx = merged.schedules.firstIndex(where: { $0.id == remoteSchedule.id }) {
                        if remoteSchedule.updatedAt > merged.schedules[idx].updatedAt {
                            merged.schedules[idx] = remoteSchedule
                        }
                    } else {
                        merged.schedules.append(remoteSchedule)
                    }
                }
            case "dailyStat":
                if let remoteStat = try? decoder.decode(DailyStatistics.self, from: payload) {
                    if let existing = merged.dailyStats[remoteStat.dateKey] {
                        merged.dailyStats[remoteStat.dateKey] = DailyStatistics(
                            dateKey: remoteStat.dateKey,
                            focusedSeconds: max(existing.focusedSeconds, remoteStat.focusedSeconds),
                            completedSessions: max(existing.completedSessions, remoteStat.completedSessions),
                            blockedAttempts: max(existing.blockedAttempts, remoteStat.blockedAttempts),
                            cancelledSessions: max(existing.cancelledSessions, remoteStat.cancelledSessions),
                            updatedAt: max(existing.updatedAt, remoteStat.updatedAt)
                        )
                    } else {
                        merged.dailyStats[remoteStat.dateKey] = remoteStat
                    }
                }
            default:
                break
            }
        }

        return merged
    }

    /// Checks the binary's actual signed entitlements (or provisioning profile) before
    /// instantiating `CKContainer(identifier:)`, avoiding fatal CloudKit assertion crashes
    /// in unsigned or un-entitled local builds.
    private func hasCloudKitEntitlement() -> Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(
                  task,
                  "com.apple.developer.icloud-services" as CFString,
                  nil
              ) else {
            return false
        }
        if let services = value as? [String] {
            return services.contains("CloudKit")
        }
        return false
        #elseif targetEnvironment(simulator)
        return false
        #else
        guard FileManager.default.ubiquityIdentityToken != nil,
              let provisionURL = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let provisionData = try? Data(contentsOf: provisionURL),
              let content = String(data: provisionData, encoding: .isoLatin1) else {
            return false
        }
        return content.contains("com.apple.developer.icloud-services")
            && content.contains(containerID)
        #endif
    }
}
