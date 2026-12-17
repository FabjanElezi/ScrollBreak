import Foundation
import Observation
import ScrollBreakCore

/// Central @Observable store for the iOS app, coordinating session lifecycle,
/// schedules, Screen Time enforcement, notifications, and CloudKit sync.
@MainActor
@Observable
public final class ScrollBreakStore {
    public private(set) var snapshot: SharedStateSnapshot
    public private(set) var now: Date = Date()
    public private(set) var syncState: CloudSyncState = .idle
    public var lastActionError: String?
    public var pendingChallengeAppName: String?

    public let screenTime: ScreenTimeManager
    public let nearbySync = NearbyPeerSyncService()
    public let calendarService = CalendarAccessService()

    private let engine = FocusSessionEngine()
    private let scheduleEvaluator = ScheduleEvaluator()
    private let statsAggregator = StatisticsAggregator()
    private let syncEngine = CloudKitSyncEngine()
    private var tickerTask: Task<Void, Never>?
    private var externalChangeObserver: NSObjectProtocol?

    public init(screenTime: ScreenTimeManager? = nil) {
        self.screenTime = screenTime ?? ScreenTimeManager()
        self.snapshot = LocalStateStore.shared.loadSnapshot()
        reconcileAndSyncOS(at: Date(), broadcastToPeers: false)
        consumePendingChallengeIfRecent(at: Date())
        startTicker()
        updateNearbySyncState()
        externalChangeObserver = NotificationCenter.default.addObserver(
            forName: .scrollBreakExternalStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.snapshot = LocalStateStore.shared.loadSnapshot()
                self.reconcileAndSyncOS(at: Date(), broadcastToPeers: true)
                self.consumePendingChallengeIfRecent(at: Date())
            }
        }
    }

    // MARK: - Derived State

    public var activeSession: FocusSession? {
        snapshot.activeSession
    }

    public var activeSchedules: [FocusSchedule] {
        scheduleEvaluator.activeSchedules(in: snapshot.schedules, at: now)
    }

    public var nextScheduledWindow: (schedule: FocusSchedule, startDate: Date)? {
        scheduleEvaluator.nextScheduledStart(in: snapshot.schedules, after: now)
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
            if ScreenTimeManager.isFreePersonalSigningBuild {
                return "Focus Active · \(active.title)"
            } else if screenTime.isShieldAppliedToOS {
                return "Shield Active · \(active.title)"
            } else if !screenTime.isAuthorized {
                return "Timer Active (Screen Time Permission Needed)"
            } else if !screenTime.hasSelectedTargets {
                return "Timer Active (No Apps Selected)"
            } else {
                return "Timer Active"
            }
        }
        if let sched = activeSchedules.first {
            return screenTime.isShieldAppliedToOS
                ? "Scheduled Shield · \(sched.name)"
                : "Scheduled Window · \(sched.name)"
        }
        if ScreenTimeManager.isFreePersonalSigningBuild {
            return "Ready to Focus"
        }
        return screenTime.isAuthorized ? "Ready to Focus" : "Screen Time Setup Needed"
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
            persistAndRefresh(updated)
            SessionNotificationManager.shared.scheduleSessionCompletion(
                at: session.targetEndDate,
                sessionTitle: session.title,
                enabled: updated.preferences.notificationsEnabled
            )
            ScrollBreakHaptics.sessionStarted()
        } catch {
            lastActionError = error.localizedDescription
            ScrollBreakHaptics.warning()
        }
    }

    @discardableResult
    public func startFocusSession(forMission mission: DailyMission) -> Bool {
        if activeSession != nil {
            lastActionError = "A focus session is already running."
            ScrollBreakHaptics.warning()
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

    public func recordIntervention(returnedToStudy: Bool) {
        var updated = snapshot
        engine.recordIntervention(in: &updated, returnedToStudy: returnedToStudy, at: Date())
        persistAndRefresh(updated)
        if returnedToStudy {
            ScrollBreakHaptics.success()
        } else {
            ScrollBreakHaptics.lightTap()
        }
    }

    @discardableResult
    public func grantScrollPass(minutes: Int = 5) -> String? {
        lastActionError = nil
        do {
            var updated = snapshot
            let expiresAt = try engine.grantScrollPass(in: &updated, minutes: minutes, at: Date())
            persistAndRefresh(updated)
            SessionNotificationManager.shared.scheduleScrollPassEnd(
                at: expiresAt,
                enabled: updated.preferences.notificationsEnabled
            )
            ScrollBreakHaptics.success()
            return nil
        } catch {
            lastActionError = error.localizedDescription
            ScrollBreakHaptics.warning()
            return error.localizedDescription
        }
    }

    public func endScrollPassEarly() {
        var updated = snapshot
        updated.scrollPassExpiresAt = nil
        persistAndRefresh(updated)
        ScrollBreakHaptics.lightTap()
    }

    public func presentScrollChallenge(appName: String = "Blocked App") {
        let now = Date()
        var updated = snapshot
        engine.reconcile(snapshot: &updated, at: now)
        if engine.isBlockingCurrentlyActive(in: updated, at: now) {
            pendingChallengeAppName = appName
        }
    }

    public func dismissScrollChallenge() {
        pendingChallengeAppName = nil
    }

    private func consumePendingChallengeIfRecent(at now: Date) {
        var updated = snapshot
        guard let appName = engine.consumePendingChallenge(in: &updated, maxAgeSeconds: 25, at: now) else {
            return
        }
        snapshot = updated
        LocalStateStore.shared.saveSnapshot(updated, at: now)
        if engine.isBlockingCurrentlyActive(in: updated, at: now) {
            pendingChallengeAppName = appName
        }
    }

    public func saveStudyTask(_ task: StudyTask) {
        var updated = snapshot
        if let idx = updated.studyTasks.firstIndex(where: { $0.id == task.id }) {
            updated.studyTasks[idx] = task
        } else {
            updated.studyTasks.insert(task, at: 0)
        }
        persistAndRefresh(updated)
    }

    public func deleteStudyTask(_ id: UUID) {
        var updated = snapshot
        updated.studyTasks.removeAll { $0.id == id }
        persistAndRefresh(updated)
    }

    public func toggleCustomMission(_ id: UUID) {
        let todayKey = DailyStatistics.dateKey(for: Date())
        var updated = snapshot
        if let idx = updated.dailyMissions.firstIndex(where: { $0.id == id }) {
            let currentlyDone = (updated.dailyMissions[idx].manualCompletedDateKey == todayKey)
            updated.dailyMissions[idx].manualCompletedDateKey = currentlyDone ? nil : todayKey
            updated.dailyMissions[idx].updatedAt = Date()
            persistAndRefresh(updated)
        }
    }

    public func addDailyMission(title: String, kind: DailyMissionKind, targetValue: Int) {
        var updated = snapshot
        updated.dailyMissions.append(
            DailyMission(title: title, kind: kind, targetValue: targetValue)
        )
        persistAndRefresh(updated)
    }

    public func deleteDailyMission(_ id: UUID) {
        var updated = snapshot
        updated.dailyMissions.removeAll { $0.id == id }
        persistAndRefresh(updated)
    }

    public func clearCustomMissions() {
        var updated = snapshot
        updated.dailyMissions.removeAll { $0.kind == .customObjective }
        persistAndRefresh(updated)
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
        persistAndRefresh(updated)
    }

    public func pauseSession() {
        lastActionError = nil
        do {
            var updated = snapshot
            try engine.pauseSession(in: &updated, at: Date())
            persistAndRefresh(updated)
            SessionNotificationManager.shared.cancelAllSessionNotifications()
            ScrollBreakHaptics.lightTap()
        } catch {
            lastActionError = error.localizedDescription
            ScrollBreakHaptics.warning()
        }
    }

    public func startBreak(minutes: Int = 15, reason: String = "Eating / Resting Break") {
        lastActionError = nil
        do {
            var updated = snapshot
            try engine.startBreak(in: &updated, minutes: minutes, reason: reason, at: Date())
            persistAndRefresh(updated)
            SessionNotificationManager.shared.cancelAllSessionNotifications()
            if let breakEndsAt = updated.activeSession?.breakEndsAt {
                SessionNotificationManager.shared.scheduleBreakEnd(
                    at: breakEndsAt,
                    enabled: updated.preferences.notificationsEnabled
                )
            }
            ScrollBreakHaptics.lightTap()
        } catch {
            lastActionError = error.localizedDescription
            ScrollBreakHaptics.warning()
        }
    }

    public func endBreak() {
        lastActionError = nil
        do {
            var updated = snapshot
            try engine.endBreak(in: &updated, at: Date())
            persistAndRefresh(updated)
            SessionNotificationManager.shared.cancelAllSessionNotifications()
            if let session = updated.activeSession {
                SessionNotificationManager.shared.scheduleSessionCompletion(
                    at: session.targetEndDate,
                    sessionTitle: session.title,
                    enabled: updated.preferences.notificationsEnabled
                )
            }
            ScrollBreakHaptics.sessionStarted()
        } catch {
            lastActionError = error.localizedDescription
            ScrollBreakHaptics.warning()
        }
    }

    public func resumeSession() {
        lastActionError = nil
        do {
            var updated = snapshot
            try engine.resumeSession(in: &updated, at: Date())
            persistAndRefresh(updated)
            if let session = updated.activeSession {
                SessionNotificationManager.shared.scheduleSessionCompletion(
                    at: session.targetEndDate,
                    sessionTitle: session.title,
                    enabled: updated.preferences.notificationsEnabled
                )
            }
            ScrollBreakHaptics.lightTap()
        } catch {
            lastActionError = error.localizedDescription
            ScrollBreakHaptics.warning()
        }
    }

    public func requestEarlyEndCooldown() {
        lastActionError = nil
        do {
            var updated = snapshot
            let evaluation = try engine.requestEarlyEndCooldown(in: &updated, at: Date())
            persistAndRefresh(updated)
            if case .cooldownInProgress(let expiresAt, _) = evaluation {
                SessionNotificationManager.shared.scheduleCooldownReady(
                    at: expiresAt,
                    enabled: updated.preferences.notificationsEnabled
                )
            }
            ScrollBreakHaptics.lightTap()
        } catch {
            lastActionError = error.localizedDescription
            ScrollBreakHaptics.warning()
        }
    }

    public func cancelPendingCooldown() {
        lastActionError = nil
        do {
            var updated = snapshot
            try engine.cancelCooldown(in: &updated, at: Date())
            persistAndRefresh(updated)
            ScrollBreakHaptics.success()
        } catch {
            lastActionError = error.localizedDescription
            ScrollBreakHaptics.warning()
        }
    }

    public func confirmEarlyEnd() {
        lastActionError = nil
        do {
            var updated = snapshot
            _ = try engine.confirmEarlyEnd(in: &updated, at: Date())
            persistAndRefresh(updated)
            SessionNotificationManager.shared.cancelAllSessionNotifications()
            ScrollBreakHaptics.warning()
            Task { await syncWithCloudKit() }
        } catch {
            lastActionError = error.localizedDescription
        }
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
        persistAndRefresh(updated)
        Task { await syncWithCloudKit() }
    }

    public func toggleSchedule(_ id: UUID, isEnabled: Bool) {
        var updated = snapshot
        if let idx = updated.schedules.firstIndex(where: { $0.id == id }) {
            updated.schedules[idx].isEnabled = isEnabled
            updated.schedules[idx].updatedAt = Date()
            persistAndRefresh(updated)
            Task { await syncWithCloudKit() }
        }
    }

    public func deleteSchedules(at offsets: IndexSet) {
        var updated = snapshot
        for index in offsets.sorted(by: >) where updated.schedules.indices.contains(index) {
            updated.schedules.remove(at: index)
        }
        persistAndRefresh(updated)
        Task { await syncWithCloudKit() }
    }

    public func updatePreferences(_ transform: (inout ScrollBreakPreferences) -> Void) {
        var updated = snapshot
        transform(&updated.preferences)
        updated.preferences.updatedAt = Date()
        persistAndRefresh(updated)
        updateNearbySyncState()
        Task { await syncWithCloudKit() }
    }

    public func toggleDomainBreakAllowance(_ id: UUID, allowDuringBreak: Bool) {
        var updated = snapshot
        if let idx = updated.blockedDomains.firstIndex(where: { $0.id == id }) {
            updated.blockedDomains[idx].allowDuringBreak = allowDuringBreak
            persistAndRefresh(updated)
        }
    }

    // MARK: - Lifecycle & Sync

    public func handleSceneDidBecomeActive() {
        // Reload from disk in case ShieldConfiguration / DeviceActivityMonitor extensions updated stats.
        let now = Date()
        snapshot = LocalStateStore.shared.loadSnapshot()
        reconcileAndSyncOS(at: now, broadcastToPeers: true)
        consumePendingChallengeIfRecent(at: now)
        updateNearbySyncState()
        calendarService.refreshPermissionAndAnalyzeIfAuthorized()
        Task { await syncWithCloudKit() }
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
        reconcileAndSyncOS(at: now, broadcastToPeers: false)
    }

    public func syncWithCloudKit() async {
        if ScreenTimeManager.isFreePersonalSigningBuild {
            syncState = .unavailable("Local mode (CloudKit requires paid Apple Developer account)")
            return
        }
        guard snapshot.preferences.iCloudSyncEnabled else {
            syncState = .unavailable("iCloud sync disabled")
            return
        }
        syncState = .syncing
        let result = await syncEngine.sync(snapshot: snapshot)
        syncState = result.state
        if result.snapshot != snapshot {
            persistAndRefresh(result.snapshot)
        }
    }

    public func exportBackupData() throws -> Data {
        try SnapshotTransferCodec().exportJSON(from: snapshot, at: Date())
    }

    public func importBackupData(_ data: Data) throws {
        let now = Date()
        let merged = try SnapshotTransferCodec().mergeBackupData(data, into: snapshot, at: now)
        persistAndRefresh(merged)
        ScrollBreakHaptics.success()
    }

    private func persistAndRefresh(_ newSnapshot: SharedStateSnapshot) {
        let currentNow = Date()
        self.now = currentNow
        var mutable = newSnapshot
        if engine.reconcile(snapshot: &mutable, at: currentNow) != nil {
            SessionNotificationManager.shared.cancelAllSessionNotifications()
        }
        self.snapshot = mutable
        LocalStateStore.shared.saveSnapshot(mutable, at: currentNow)
        screenTime.syncEnforcement(
            isBlockingActive: engine.isBlockingCurrentlyActive(in: mutable, at: currentNow),
            activeSession: mutable.activeSession,
            schedules: mutable.schedules
        )
        LiveActivityManager.shared.sync(
            with: mutable.activeSession,
            blockedTargetCount: screenTime.selectedCount,
            at: currentNow
        )
        LiveActivityManager.shared.reloadHomeWidgets()
        nearbySync.broadcast(snapshot: mutable, at: currentNow)
    }

    private func reconcileAndSyncOS(at currentNow: Date, broadcastToPeers: Bool = true) {
        self.now = currentNow
        var updated = snapshot
        let completed = engine.reconcile(snapshot: &updated, at: currentNow)
        let stateChanged = (updated != snapshot)
        self.snapshot = updated
        LocalStateStore.shared.saveSnapshot(updated, at: currentNow)
        screenTime.syncEnforcement(
            isBlockingActive: engine.isBlockingCurrentlyActive(in: updated, at: currentNow),
            activeSession: updated.activeSession,
            schedules: updated.schedules
        )
        LiveActivityManager.shared.sync(
            with: updated.activeSession,
            blockedTargetCount: screenTime.selectedCount,
            at: currentNow
        )
        LiveActivityManager.shared.reloadHomeWidgets()
        if completed != nil {
            SessionNotificationManager.shared.cancelAllSessionNotifications()
            ScrollBreakHaptics.success()
            Task { await syncWithCloudKit() }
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
        } else if updated.activeSession?.status == .paused {
            SessionNotificationManager.shared.cancelAllSessionNotifications()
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

        // Periodically reload extension- or intent-written state (attempts, pause/resume from Dynamic Island or Shortcuts)
        let diskSnapshot = LocalStateStore.shared.loadSnapshot()
        if diskSnapshot.activeSession?.updatedAt != snapshot.activeSession?.updatedAt
            || diskSnapshot.activeSession?.status != snapshot.activeSession?.status {
            snapshot = diskSnapshot
            reconcileAndSyncOS(at: currentNow)
            return
        }

        var merged = snapshot
        let key = DailyStatistics.dateKey(for: currentNow)
        if let diskStat = diskSnapshot.dailyStats[key],
           diskStat.blockedAttempts > (merged.dailyStats[key]?.blockedAttempts ?? 0) {
            merged.dailyStats[key]?.blockedAttempts = diskStat.blockedAttempts
            if var active = merged.activeSession, let diskActive = diskSnapshot.activeSession {
                active.blockedAttemptsDuringSession = max(active.blockedAttemptsDuringSession, diskActive.blockedAttemptsDuringSession)
                merged.activeSession = active
            }
            snapshot = merged
            LiveActivityManager.shared.sync(
                with: merged.activeSession,
                blockedTargetCount: screenTime.selectedCount,
                at: currentNow
            )
        }

        if let passExpiresAt = snapshot.scrollPassExpiresAt, currentNow >= passExpiresAt {
            reconcileAndSyncOS(at: currentNow)
            return
        }

        if let active = snapshot.activeSession, active.isEnforcingBlock {
            if active.status == .onBreak, let breakEndsAt = active.breakEndsAt, currentNow >= breakEndsAt {
                reconcileAndSyncOS(at: currentNow)
            } else if active.status != .paused && active.status != .onBreak && currentNow >= active.targetEndDate {
                reconcileAndSyncOS(at: currentNow)
            }
        }
    }
}
