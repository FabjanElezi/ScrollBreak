import Foundation
import Observation
import ScrollBreakCore

@MainActor
@Observable
public final class MacScrollBreakStore {
    public private(set) var snapshot: SharedStateSnapshot
    public private(set) var now: Date = Date()
    public private(set) var syncState: CloudSyncState = .idle
    public var lastActionError: String?

    public let browserBridge: BrowserExtensionService
    public let nearbySync = NearbyPeerSyncService()
    public let calendarService = CalendarAccessService()

    private let engine = FocusSessionEngine()
    private let scheduleEvaluator = ScheduleEvaluator()
    private let statsAggregator = StatisticsAggregator()
    private let syncEngine = CloudKitSyncEngine()
    private var tickerTask: Task<Void, Never>?

    public init(browserBridge: BrowserExtensionService? = nil) {
        self.browserBridge = browserBridge ?? BrowserExtensionService()
        self.snapshot = LocalStateStore.shared.loadSnapshot()
        reconcile(at: Date(), broadcastToPeers: false)
        startTicker()
        updateNearbySyncState()
    }

    // MARK: - Derived State

    public var activeSession: FocusSession? {
        snapshot.activeSession
    }

    public var activeSchedules: [FocusSchedule] {
        scheduleEvaluator.activeSchedules(in: snapshot.schedules, at: now)
    }

    public var isBlockingActive: Bool {
        engine.isBlockingCurrentlyActive(in: snapshot, at: now)
    }

    public var isScrollPassActive: Bool {
        engine.isScrollPassActive(in: snapshot, at: now)
    }

    public var scrollPassRemainingSeconds: TimeInterval {
        engine.scrollPassRemainingSeconds(in: snapshot, at: now)
    }

    public var blockingStatusLabel: String {
        if isScrollPassActive {
            return "Scroll Pass · \(ScrollBreakTheme.formatCountdown(scrollPassRemainingSeconds)) left"
        }
        if let active = activeSession, active.isEnforcingBlock {
            if active.status == .onBreak {
                return "Break Mode · YouTube Unlocked"
            }
            return "Blocking Websites · \(active.title)"
        }
        if let sched = activeSchedules.first {
            return "Scheduled Block · \(sched.name)"
        }
        return "Standby · Ready to Focus"
    }

    public var statisticsSummary: StatisticsSummary {
        statsAggregator.summarize(snapshot: snapshot, referenceDate: now)
    }

    public var earlyEndEvaluation: EarlyEndEvaluation? {
        guard let active = activeSession, active.isEnforcingBlock else { return nil }
        return AntiImpulsePolicy().evaluateEarlyEnd(for: active, at: now)
    }

    public var missionProgress: [DailyMissionProgress] {
        DailyMissionEvaluator().evaluate(missions: snapshot.dailyMissions, snapshot: snapshot, at: now)
    }

    // MARK: - Session Actions

    public func startFocusSession(
        preset: SessionPreset,
        strictMode: Bool,
        title: String = "Study Focus",
        taskTitle: String? = nil,
        objective: String? = nil
    ) {
        lastActionError = nil
        do {
            var updated = snapshot
            let session = try engine.startSession(
                in: &updated,
                preset: preset,
                title: title,
                taskTitle: taskTitle,
                objective: objective,
                strictMode: strictMode,
                at: Date()
            )
            persist(updated)
            SessionNotificationManager.shared.scheduleSessionCompletion(
                at: session.targetEndDate,
                sessionTitle: session.title,
                enabled: updated.preferences.notificationsEnabled
            )
        } catch {
            lastActionError = error.localizedDescription
        }
    }

    public func recordIntervention(returnedToStudy: Bool) {
        var updated = snapshot
        engine.recordIntervention(in: &updated, returnedToStudy: returnedToStudy, at: Date())
        persist(updated)
    }

    @discardableResult
    public func grantScrollPass(minutes: Int = 5) -> String? {
        lastActionError = nil
        do {
            var updated = snapshot
            let expiresAt = try engine.grantScrollPass(in: &updated, minutes: minutes, at: Date())
            persist(updated)
            SessionNotificationManager.shared.scheduleScrollPassEnd(
                at: expiresAt,
                enabled: updated.preferences.notificationsEnabled
            )
            return nil
        } catch {
            lastActionError = error.localizedDescription
            return error.localizedDescription
        }
    }

    public func endScrollPassEarly() {
        var updated = snapshot
        updated.scrollPassExpiresAt = nil
        persist(updated)
    }

    public func saveStudyTask(_ task: StudyTask) {
        var updated = snapshot
        if let idx = updated.studyTasks.firstIndex(where: { $0.id == task.id }) {
            updated.studyTasks[idx] = task
        } else {
            updated.studyTasks.insert(task, at: 0)
        }
        persist(updated)
    }

    public func deleteStudyTask(_ id: UUID) {
        var updated = snapshot
        updated.studyTasks.removeAll { $0.id == id }
        persist(updated)
    }

    @discardableResult
    public func startFocusSession(forMission mission: DailyMission) -> Bool {
        if activeSession != nil {
            lastActionError = "A focus session is already running."
            return false
        }
        let params = engine.focusParameters(for: mission, savedTasks: snapshot.studyTasks)
        startFocusSession(
            preset: params.preset,
            strictMode: snapshot.preferences.strictModeDefault,
            title: params.title,
            taskTitle: params.title,
            objective: params.objective
        )
        return lastActionError == nil
    }

    public func toggleCustomMission(_ id: UUID) {
        let todayKey = DailyStatistics.dateKey(for: Date())
        var updated = snapshot
        if let idx = updated.dailyMissions.firstIndex(where: { $0.id == id }) {
            let currentlyDone = (updated.dailyMissions[idx].manualCompletedDateKey == todayKey)
            updated.dailyMissions[idx].manualCompletedDateKey = currentlyDone ? nil : todayKey
            updated.dailyMissions[idx].updatedAt = Date()
            persist(updated)
        }
    }

    public func addDailyMission(title: String, kind: DailyMissionKind, targetValue: Int) {
        var updated = snapshot
        updated.dailyMissions.append(
            DailyMission(title: title, kind: kind, targetValue: targetValue)
        )
        persist(updated)
    }

    public func deleteDailyMission(_ id: UUID) {
        var updated = snapshot
        updated.dailyMissions.removeAll { $0.id == id }
        persist(updated)
    }

    public func clearCustomMissions() {
        var updated = snapshot
        updated.dailyMissions.removeAll { $0.kind == .customObjective }
        persist(updated)
    }

    public func importParsedTasks(_ items: [ParsedStudyTaskItem], alsoCreateMissions: Bool) {
        guard !items.isEmpty else { return }
        var updated = snapshot
        for item in items.reversed() {
            let task = item.toStudyTask()
            if !updated.studyTasks.contains(where: { $0.title.caseInsensitiveCompare(task.title) == .orderedSame }) {
                updated.studyTasks.insert(task, at: 0)
            }
        }
        if alsoCreateMissions {
            for item in items {
                let missionTitle = "\(item.title) (\(item.preset.title))"
                if !updated.dailyMissions.contains(where: { $0.title.caseInsensitiveCompare(missionTitle) == .orderedSame }) {
                    updated.dailyMissions.append(
                        DailyMission(title: missionTitle, kind: .customObjective, targetValue: 1)
                    )
                }
            }
        }
        persist(updated)
    }

    public func pauseSession() {
        lastActionError = nil
        do {
            var updated = snapshot
            try engine.pauseSession(in: &updated, at: Date())
            persist(updated)
            SessionNotificationManager.shared.cancelAllSessionNotifications()
        } catch {
            lastActionError = error.localizedDescription
        }
    }

    public func startBreak(minutes: Int = 15, reason: String = "Eating / Resting Break") {
        lastActionError = nil
        do {
            var updated = snapshot
            try engine.startBreak(in: &updated, minutes: minutes, reason: reason, at: Date())
            persist(updated)
            SessionNotificationManager.shared.cancelAllSessionNotifications()
            if let breakEndsAt = updated.activeSession?.breakEndsAt {
                SessionNotificationManager.shared.scheduleBreakEnd(
                    at: breakEndsAt,
                    enabled: updated.preferences.notificationsEnabled
                )
            }
        } catch {
            lastActionError = error.localizedDescription
        }
    }

    public func endBreak() {
        lastActionError = nil
        do {
            var updated = snapshot
            try engine.endBreak(in: &updated, at: Date())
            persist(updated)
            SessionNotificationManager.shared.cancelAllSessionNotifications()
            if let session = updated.activeSession {
                SessionNotificationManager.shared.scheduleSessionCompletion(
                    at: session.targetEndDate,
                    sessionTitle: session.title,
                    enabled: updated.preferences.notificationsEnabled
                )
            }
        } catch {
            lastActionError = error.localizedDescription
        }
    }

    public func resumeSession() {
        lastActionError = nil
        do {
            var updated = snapshot
            try engine.resumeSession(in: &updated, at: Date())
            persist(updated)
            if let session = updated.activeSession {
                SessionNotificationManager.shared.scheduleSessionCompletion(
                    at: session.targetEndDate,
                    sessionTitle: session.title,
                    enabled: updated.preferences.notificationsEnabled
                )
            }
        } catch {
            lastActionError = error.localizedDescription
        }
    }

    public func requestEarlyEndCooldown() {
        lastActionError = nil
        do {
            var updated = snapshot
            let evaluation = try engine.requestEarlyEndCooldown(in: &updated, at: Date())
            persist(updated)
            if case .cooldownInProgress(let expiresAt, _) = evaluation {
                SessionNotificationManager.shared.scheduleCooldownReady(
                    at: expiresAt,
                    enabled: updated.preferences.notificationsEnabled
                )
            }
        } catch {
            lastActionError = error.localizedDescription
        }
    }

    public func cancelPendingCooldown() {
        lastActionError = nil
        do {
            var updated = snapshot
            try engine.cancelCooldown(in: &updated, at: Date())
            persist(updated)
        } catch {
            lastActionError = error.localizedDescription
        }
    }

    public func confirmEarlyEnd() {
        lastActionError = nil
        do {
            var updated = snapshot
            _ = try engine.confirmEarlyEnd(in: &updated, at: Date())
            persist(updated)
            SessionNotificationManager.shared.cancelAllSessionNotifications()
            Task { await syncWithCloudKit() }
        } catch {
            lastActionError = error.localizedDescription
        }
    }

    // MARK: - Website Blocking Rules

    public func addBlockedDomain(_ rawInput: String) {
        lastActionError = nil
        let rule = BlockedDomainRule(domain: rawInput, includeSubdomains: true, isEnabled: true, isDefault: false)
        guard rule.isValidHost else {
            lastActionError = "Enter a valid domain such as instagram.com or reddit.com."
            return
        }
        var updated = snapshot
        if !updated.blockedDomains.contains(where: { $0.domain == rule.domain }) {
            updated.blockedDomains.append(rule)
            persist(updated)
        }
    }

    public func toggleDomain(_ id: UUID, isEnabled: Bool) {
        var updated = snapshot
        if let idx = updated.blockedDomains.firstIndex(where: { $0.id == id }) {
            updated.blockedDomains[idx].isEnabled = isEnabled
            persist(updated)
        }
    }

    public func toggleDomainBreakAllowance(_ id: UUID, allowDuringBreak: Bool) {
        var updated = snapshot
        if let idx = updated.blockedDomains.firstIndex(where: { $0.id == id }) {
            updated.blockedDomains[idx].allowDuringBreak = allowDuringBreak
            persist(updated)
        }
    }

    public func removeDomain(_ id: UUID) {
        var updated = snapshot
        updated.blockedDomains.removeAll { $0.id == id && !$0.isDefault }
        persist(updated)
    }

    // MARK: - Schedules & Preferences

    public func upsertSchedule(_ schedule: FocusSchedule) {
        var updated = snapshot
        var edited = schedule
        edited.updatedAt = Date()
        if let idx = updated.schedules.firstIndex(where: { $0.id == edited.id }) {
            updated.schedules[idx] = edited
        } else {
            updated.schedules.append(edited)
        }
        persist(updated)
        Task { await syncWithCloudKit() }
    }

    public func toggleSchedule(_ id: UUID, isEnabled: Bool) {
        var updated = snapshot
        if let idx = updated.schedules.firstIndex(where: { $0.id == id }) {
            updated.schedules[idx].isEnabled = isEnabled
            updated.schedules[idx].updatedAt = Date()
            persist(updated)
            Task { await syncWithCloudKit() }
        }
    }

    public func deleteSchedule(_ id: UUID) {
        var updated = snapshot
        updated.schedules.removeAll { $0.id == id }
        persist(updated)
        Task { await syncWithCloudKit() }
    }

    public func updatePreferences(_ transform: (inout ScrollBreakPreferences) -> Void) {
        var updated = snapshot
        transform(&updated.preferences)
        updated.preferences.updatedAt = Date()
        persist(updated)
        updateNearbySyncState()
        Task { await syncWithCloudKit() }
    }

    // MARK: - Lifecycle & Sync

    public func refreshFromDiskAndExtensions() {
        let disk = LocalStateStore.shared.loadSnapshot()
        var merged = snapshot
        merged.lastChromeHeartbeat = disk.lastChromeHeartbeat
        merged.lastSafariHeartbeat = disk.lastSafariHeartbeat
        let key = DailyStatistics.dateKey(for: Date())
        if let diskStat = disk.dailyStats[key] {
            var localStat = merged.dailyStats[key] ?? DailyStatistics(dateKey: key)
            localStat.blockedAttempts = max(localStat.blockedAttempts, diskStat.blockedAttempts)
            merged.dailyStats[key] = localStat
        }
        snapshot = merged
        browserBridge.refreshStatus()
        updateNearbySyncState()
        calendarService.refreshPermissionAndAnalyzeIfAuthorized()
    }

    private func updateNearbySyncState() {
        if snapshot.preferences.nearbySyncEnabled {
            nearbySync.start(
                snapshotProvider: { [weak self] in
                    self?.snapshot ?? LocalStateStore.shared.loadSnapshot()
                },
                onRemoteMerge: { [weak self] payload in
                    self?.applyIncomingPeerPayload(payload)
                }
            )
        } else {
            nearbySync.stop()
        }
    }

    private func applyIncomingPeerPayload(_ payload: PeerSyncPayload) {
        let now = Date()
        let result = PeerSyncMerger().merge(payload: payload, into: snapshot, at: now)
        guard result.didChange else { return }
        snapshot = result.snapshot
        reconcile(at: now, broadcastToPeers: false)
    }

    public func syncWithCloudKit() async {
        guard snapshot.preferences.iCloudSyncEnabled else {
            syncState = .unavailable("iCloud sync disabled")
            return
        }
        syncState = .syncing
        let result = await syncEngine.sync(snapshot: snapshot)
        syncState = result.state
        if result.snapshot != snapshot {
            persist(result.snapshot)
        }
    }

    public func exportBackupData() throws -> Data {
        try SnapshotTransferCodec().exportJSON(from: snapshot, at: Date())
    }

    public func importBackupData(_ data: Data) throws {
        let now = Date()
        let merged = try SnapshotTransferCodec().mergeBackupData(data, into: snapshot, at: now)
        persist(merged)
    }

    private func persist(_ newSnapshot: SharedStateSnapshot) {
        let currentNow = Date()
        self.now = currentNow
        var mutable = newSnapshot
        if engine.reconcile(snapshot: &mutable, at: currentNow) != nil {
            SessionNotificationManager.shared.cancelAllSessionNotifications()
        }
        self.snapshot = mutable
        LocalStateStore.shared.saveSnapshot(mutable, at: currentNow)
        nearbySync.broadcast(snapshot: mutable, at: currentNow)
    }

    private func reconcile(at currentNow: Date, broadcastToPeers: Bool = true) {
        self.now = currentNow
        var updated = snapshot
        let completed = engine.reconcile(snapshot: &updated, at: currentNow)
        let stateChanged = (updated != snapshot)
        self.snapshot = updated
        LocalStateStore.shared.saveSnapshot(updated, at: currentNow)
        if completed != nil {
            SessionNotificationManager.shared.cancelAllSessionNotifications()
        } else if let active = updated.activeSession, active.status == .onBreak, let breakEndsAt = active.breakEndsAt {
            SessionNotificationManager.shared.scheduleBreakEnd(
                at: breakEndsAt,
                enabled: updated.preferences.notificationsEnabled
            )
        } else if let active = updated.activeSession, active.status == .active || active.status == .cooldownPending {
            SessionNotificationManager.shared.scheduleSessionCompletion(
                at: active.targetEndDate,
                sessionTitle: active.title,
                enabled: updated.preferences.notificationsEnabled
            )
        }
        if broadcastToPeers && stateChanged {
            nearbySync.broadcast(snapshot: updated, at: currentNow)
        }
    }

    private func startTicker() {
        tickerTask?.cancel()
        tickerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                self.tick()
            }
        }
    }

    private func tick() {
        let currentNow = Date()
        self.now = currentNow

        // Poll shared store for browser extension blocked attempts & heartbeats
        let disk = LocalStateStore.shared.loadSnapshot()
        var merged = snapshot
        merged.lastChromeHeartbeat = disk.lastChromeHeartbeat
        merged.lastSafariHeartbeat = disk.lastSafariHeartbeat
        let key = DailyStatistics.dateKey(for: currentNow)
        if let diskStat = disk.dailyStats[key],
           diskStat.blockedAttempts > (merged.dailyStats[key]?.blockedAttempts ?? 0) {
            merged.dailyStats[key]?.blockedAttempts = diskStat.blockedAttempts
            if var active = merged.activeSession {
                active.blockedAttemptsDuringSession = max(
                    active.blockedAttemptsDuringSession,
                    disk.activeSession?.blockedAttemptsDuringSession ?? 0
                )
                merged.activeSession = active
            }
        }
        snapshot = merged

        if let passExpiresAt = snapshot.scrollPassExpiresAt, currentNow >= passExpiresAt {
            reconcile(at: currentNow)
            return
        }

        if let active = snapshot.activeSession, active.isEnforcingBlock {
            if active.status == .onBreak, let breakEndsAt = active.breakEndsAt, currentNow >= breakEndsAt {
                reconcile(at: currentNow)
            } else if active.status != .paused && active.status != .onBreak && currentNow >= active.targetEndDate {
                reconcile(at: currentNow)
                Task { await syncWithCloudKit() }
            }
        }
    }
}
