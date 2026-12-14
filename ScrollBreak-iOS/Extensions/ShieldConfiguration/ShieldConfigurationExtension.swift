import Foundation
import ManagedSettings
import ManagedSettingsUI
import ScrollBreakCore
import UIKit

/// Renders the custom dark-first ScrollBreak shield over blocked apps and web domains.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        recordDebouncedShieldPresentation()
        return makeConfiguration(
            targetName: application.localizedDisplayName ?? "this app"
        )
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        recordDebouncedShieldPresentation()
        return makeConfiguration(
            targetName: application.localizedDisplayName ?? category.localizedDisplayName ?? "this app"
        )
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        recordDebouncedShieldPresentation()
        return makeConfiguration(
            targetName: webDomain.domain ?? "this website"
        )
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        recordDebouncedShieldPresentation()
        return makeConfiguration(
            targetName: webDomain.domain ?? "this website"
        )
    }

    private func makeConfiguration(targetName: String) -> ShieldConfiguration {
        let snapshot = LocalStateStore.shared.loadSnapshot()
        let reason: String
        if let active = snapshot.activeSession, active.isEnforcingBlock {
            let remaining = ScrollBreakThemeHelper.countdown(active.remainingSeconds(at: Date()))
            reason = "\(active.title) · \(remaining) remaining"
        } else if let schedule = ScheduleEvaluator().activeSchedules(in: snapshot.schedules, at: Date()).first {
            reason = "Scheduled block: \(schedule.name)"
        } else {
            reason = "Focus protection active"
        }

        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 44, weight: .semibold)
        let icon = UIImage(systemName: "hand.raised.shield.fill", withConfiguration: symbolConfig)?
            .withTintColor(UIColor(red: 0.357, green: 0.486, blue: 0.980, alpha: 1.0), renderingMode: .alwaysOriginal)

        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor(red: 0.043, green: 0.051, blue: 0.067, alpha: 0.96),
            icon: icon,
            title: ShieldConfiguration.Label(
                text: "ScrollBreak",
                color: .white
            ),
            subtitle: ShieldConfiguration.Label(
                text: "You paused \(targetName) to protect your study time.\n\(reason)",
                color: UIColor(white: 0.78, alpha: 1.0)
            ),
            primaryButtonLabel: ShieldConfiguration.Label(
                text: "Return to Focus",
                color: .white
            ),
            primaryButtonBackgroundColor: UIColor(red: 0.357, green: 0.486, blue: 0.980, alpha: 1.0),
            secondaryButtonLabel: nil
        )
    }

    private func recordDebouncedShieldPresentation() {
        let defaults = UserDefaults(suiteName: ScrollBreakIdentifiers.appGroupID) ?? .standard
        let key = "scrollbreak.lastShieldPresentationTimestamp"
        let now = Date().timeIntervalSince1970
        let last = defaults.double(forKey: key)
        // Avoid double counting rapid system re-renders within 10 seconds
        guard now - last >= 10 else { return }
        defaults.set(now, forKey: key)
        LocalStateStore.shared.recordBlockedAttempt(at: Date())
    }
}

private enum ScrollBreakThemeHelper {
    static func countdown(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
