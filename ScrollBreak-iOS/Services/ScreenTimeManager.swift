import Combine
import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings
import Observation
import ScrollBreakCore

/// Manages Apple's Screen Time APIs (`FamilyControls`, `ManagedSettings`, `DeviceActivity`).
/// Never simulates blocking or fakes authorization status.
@MainActor
@Observable
public final class ScreenTimeManager {
    #if FREE_PERSONAL_SIGNING
    public static let isFreePersonalSigningBuild = true
    #else
    public static let isFreePersonalSigningBuild = false
    #endif

    public private(set) var authorizationStatus: AuthorizationStatus = .notDetermined
    public private(set) var lastAuthorizationError: String?
    public private(set) var lastDeviceActivityError: String?
    public private(set) var isShieldAppliedToOS: Bool = false

    public var selection: FamilyActivitySelection {
        didSet {
            persistSelection()
            if isShieldAppliedToOS {
                applyShieldsNow(isOnBreak: lastKnownBreakState)
            }
        }
    }

    /// Optional secondary selection (e.g. YouTube) temporarily allowed during Eating/Resting Break mode.
    public var breakAllowedSelection: FamilyActivitySelection {
        didSet {
            persistBreakSelection()
            if isShieldAppliedToOS {
                applyShieldsNow(isOnBreak: lastKnownBreakState)
            }
        }
    }

    private let store = ManagedSettingsStore(named: .init(ScrollBreakIdentifiers.managedSettingsStoreName))
    private let center = DeviceActivityCenter()
    private var cancellable: AnyCancellable?
    private var lastKnownBreakState = false

    public init() {
        if let data = LocalStateStore.shared.loadFamilyActivitySelectionData(),
           let decoded = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) {
            self.selection = decoded
        } else {
            self.selection = FamilyActivitySelection()
        }

        if let breakData = UserDefaults.standard.data(forKey: "scrollbreak.breakAllowedSelectionData"),
           let decodedBreak = try? JSONDecoder().decode(FamilyActivitySelection.self, from: breakData) {
            self.breakAllowedSelection = decodedBreak
        } else {
            self.breakAllowedSelection = FamilyActivitySelection()
        }

        self.authorizationStatus = Self.isFreePersonalSigningBuild
            ? .notDetermined
            : AuthorizationCenter.shared.authorizationStatus
        if !Self.isFreePersonalSigningBuild {
            self.cancellable = AuthorizationCenter.shared.$authorizationStatus
                .receive(on: RunLoop.main)
                .sink { [weak self] newStatus in
                    self?.authorizationStatus = newStatus
                }
        }
    }

    public var isAuthorized: Bool {
        authorizationStatus == .approved
    }

    public var selectedCount: Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    public var hasSelectedTargets: Bool {
        selectedCount > 0
    }

    public var statusDescription: String {
        switch authorizationStatus {
        case .approved:
            return "Authorized (Individual)"
        case .denied:
            return "Denied in Screen Time"
        case .notDetermined:
            return "Not Requested"
        @unknown default:
            return "Unknown Status"
        }
    }

    public func requestAuthorization() async {
        lastAuthorizationError = nil
        if Self.isFreePersonalSigningBuild {
            lastAuthorizationError = "This build uses Free Personal Apple ID signing (`ScrollBreakFree`), which cannot include Apple's paid `com.apple.developer.family-controls` entitlement. Use the Shortcuts App-Open Automation or iOS Screen Time App Limits below instead."
            return
        }
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        } catch {
            authorizationStatus = AuthorizationCenter.shared.authorizationStatus
            lastAuthorizationError = describeAuthorizationError(error)
        }
    }

    public func syncEnforcement(isBlockingActive: Bool, activeSession: FocusSession?, schedules: [FocusSchedule]) {
        refreshDeviceActivitySchedules(activeSession: activeSession, schedules: schedules)

        let isOnBreak = (activeSession?.status == .onBreak)
        lastKnownBreakState = isOnBreak

        if isBlockingActive && isAuthorized && hasSelectedTargets {
            applyShieldsNow(isOnBreak: isOnBreak)
        } else {
            clearShieldsNow()
        }
    }

    public func applyShieldsNow(isOnBreak: Bool = false) {
        guard isAuthorized else {
            isShieldAppliedToOS = false
            return
        }
        guard hasSelectedTargets else {
            clearShieldsNow()
            return
        }

        if isOnBreak {
            let apps = selection.applicationTokens.subtracting(breakAllowedSelection.applicationTokens)
            let cats = selection.categoryTokens.subtracting(breakAllowedSelection.categoryTokens)
            let domains = selection.webDomainTokens.subtracting(breakAllowedSelection.webDomainTokens)
            store.shield.applications = apps.isEmpty ? nil : apps
            store.shield.applicationCategories = cats.isEmpty ? nil : .specific(cats)
            store.shield.webDomains = domains.isEmpty ? nil : domains
            isShieldAppliedToOS = !(apps.isEmpty && cats.isEmpty && domains.isEmpty)
        } else {
            store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
            store.shield.applicationCategories = selection.categoryTokens.isEmpty
                ? nil
                : .specific(selection.categoryTokens)
            store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
            isShieldAppliedToOS = true
        }
    }

    public func clearShieldsNow() {
        store.clearAllSettings()
        isShieldAppliedToOS = false
    }

    /// Registers DeviceActivity intervals so `DeviceActivityMonitorExtension` can enforce
    /// shields in the background at start/end boundaries even when the app is closed.
    public func refreshDeviceActivitySchedules(activeSession: FocusSession?, schedules: [FocusSchedule]) {
        guard isAuthorized else {
            lastDeviceActivityError = nil
            return
        }

        // Stop existing ScrollBreak activities before re-registering current state.
        let existing = center.activities.filter { $0.rawValue.hasPrefix("scrollbreak.") }
        if !existing.isEmpty {
            center.stopMonitoring(existing)
        }

        var errors: [String] = []

        // Register active manual session window only when actively counting down (not paused).
        // Ensures at least a 15-minute window so DeviceActivityCenter never rejects resumed short remainders.
        if let session = activeSession,
           session.status == .active || session.status == .cooldownPending,
           session.targetEndDate > Date() {
            let minimumStart = session.targetEndDate.addingTimeInterval(-15 * 60)
            let anchorStart = min(session.startedAt, minimumStart)
            let startComps = Calendar.current.dateComponents([.hour, .minute, .second], from: anchorStart)
            let endComps = Calendar.current.dateComponents([.hour, .minute, .second], from: session.targetEndDate)
            let activitySchedule = DeviceActivitySchedule(
                intervalStart: startComps,
                intervalEnd: endComps,
                repeats: false
            )
            let name = DeviceActivityName("scrollbreak.session.\(session.id.uuidString)")
            do {
                try center.startMonitoring(name, during: activitySchedule)
            } catch {
                errors.append(error.localizedDescription)
            }
        }

        // Register enabled recurring study schedules (DeviceActivityCenter supports up to 20).
        for schedule in schedules.filter({ $0.isEnabled && !$0.weekdays.isEmpty }).prefix(15) {
            let activitySchedule = DeviceActivitySchedule(
                intervalStart: schedule.startTime.dateComponents(),
                intervalEnd: schedule.endTime.dateComponents(),
                repeats: true
            )
            let name = DeviceActivityName("scrollbreak.schedule.\(schedule.id.uuidString)")
            do {
                try center.startMonitoring(name, during: activitySchedule)
            } catch {
                errors.append("\(schedule.name): \(error.localizedDescription)")
            }
        }

        lastDeviceActivityError = errors.isEmpty ? nil : errors.joined(separator: "\n")
    }

    private func persistSelection() {
        let data = try? JSONEncoder().encode(selection)
        LocalStateStore.shared.saveFamilyActivitySelectionData(data)
    }

    private func persistBreakSelection() {
        let data = try? JSONEncoder().encode(breakAllowedSelection)
        UserDefaults.standard.set(data, forKey: "scrollbreak.breakAllowedSelectionData")
    }

    private func describeAuthorizationError(_ error: Error) -> String {
        #if targetEnvironment(simulator)
        return "Screen Time FamilyControls authorization requires a physical iPhone with the Family Controls capability/entitlement signed in Xcode. Simulator error: \(error.localizedDescription)"
        #else
        return "Authorization failed (\(error.localizedDescription)). Ensure the Family Controls capability is enabled and approved for this bundle ID."
        #endif
    }
}
