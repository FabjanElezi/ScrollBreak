import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings
import ScrollBreakCore

/// Executes background shield enforcement when scheduled study windows or manual sessions start or end,
/// even when the main ScrollBreak app is closed, suspended, or after device restart.
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let store = ManagedSettingsStore(named: .init(ScrollBreakIdentifiers.managedSettingsStoreName))

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        reconcileShields(endedSessionActivity: false)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        let isSessionEnd = activity.rawValue.hasPrefix("scrollbreak.session.")
        reconcileShields(endedSessionActivity: isSessionEnd)
    }

    /// Evaluates weekday-aware schedules and manual focus sessions before applying or clearing shields.
    /// `DeviceActivitySchedule` repeats daily, so checking `ScheduleEvaluator` here ensures
    /// non-selected weekdays remain unblocked.
    private func reconcileShields(endedSessionActivity: Bool) {
        var snapshot = LocalStateStore.shared.loadSnapshot()
        let engine = FocusSessionEngine()
        let now = Date()
        // Allow a small tolerance when DeviceActivity fires intervalDidEnd slightly before targetEndDate.
        let reconcileDate = endedSessionActivity ? now.addingTimeInterval(15) : now
        engine.reconcile(snapshot: &snapshot, at: reconcileDate)
        LocalStateStore.shared.saveSnapshot(snapshot, at: now)

        if engine.isBlockingCurrentlyActive(in: snapshot, at: now) {
            applySavedSelectionShields()
        } else {
            store.clearAllSettings()
        }
    }

    private func applySavedSelectionShields() {
        guard let data = LocalStateStore.shared.loadFamilyActivitySelectionData(),
              let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else {
            return
        }

        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty
            ? nil
            : .specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
    }
}
