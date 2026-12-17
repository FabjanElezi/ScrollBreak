import Foundation
import UserNotifications

/// Schedules local completion and cooldown notifications on iOS and macOS.
@MainActor
public final class SessionNotificationManager {
    public static let shared = SessionNotificationManager()

    private enum NotificationID {
        static let sessionComplete = "scrollbreak.session.complete"
        static let cooldownReady = "scrollbreak.cooldown.ready"
        static let breakComplete = "scrollbreak.break.complete"
        static let scrollPassEnd = "scrollbreak.scrollpass.end"
    }

    private init() {}

    public func requestAuthorizationIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    public func scheduleSessionCompletion(at endDate: Date, sessionTitle: String, enabled: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [NotificationID.sessionComplete])

        guard enabled else { return }
        let interval = endDate.timeIntervalSinceNow
        guard interval > 2 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Focus Session Complete"
        content.body = "\(sessionTitle) finished. Distracting apps and sites are now unblocked."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: NotificationID.sessionComplete, content: content, trigger: trigger)
        center.add(request)
    }

    public func scheduleCooldownReady(at expiresAt: Date, enabled: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [NotificationID.cooldownReady])

        guard enabled else { return }
        let interval = expiresAt.timeIntervalSinceNow
        guard interval > 2 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Cooldown Finished"
        content.body = "If you still want to end your focus session early, you can now confirm in ScrollBreak."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: NotificationID.cooldownReady, content: content, trigger: trigger)
        center.add(request)
    }

    public func scheduleBreakEnd(at endDate: Date, enabled: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [NotificationID.breakComplete])

        guard enabled else { return }
        let interval = endDate.timeIntervalSinceNow
        guard interval > 2 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Break Finished"
        content.body = "Your study timer has resumed and YouTube is blocked again."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: NotificationID.breakComplete, content: content, trigger: trigger)
        center.add(request)
    }

    public func scheduleScrollPassEnd(at expiresAt: Date, enabled: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [NotificationID.scrollPassEnd])

        guard enabled else { return }
        let interval = expiresAt.timeIntervalSinceNow
        guard interval > 2 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Scroll Pass Ended — Blocking Active"
        content.body = "Your 5-minute Scroll Pass expired. Instagram, TikTok, and distracting sites are blocked again."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: NotificationID.scrollPassEnd, content: content, trigger: trigger)
        center.add(request)
    }

    public func cancelAllSessionNotifications() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [NotificationID.sessionComplete, NotificationID.cooldownReady, NotificationID.breakComplete, NotificationID.scrollPassEnd]
        )
    }
}
