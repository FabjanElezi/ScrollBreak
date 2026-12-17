import AppIntents
import Foundation
import ScrollBreakCore
#if os(iOS)
import WidgetKit
#endif

public enum FocusDurationOption: String, AppEnum, Sendable {
    case twentyFive = "25"
    case fifty = "50"
    case ninety = "90"

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Focus Duration")
    public static let caseDisplayRepresentations: [FocusDurationOption: DisplayRepresentation] = [
        .twentyFive: "25 minutes",
        .fifty: "50 minutes",
        .ninety: "90 minutes"
    ]

    var preset: SessionPreset {
        switch self {
        case .twentyFive: return .short
        case .fifty: return .medium
        case .ninety: return .deep
        }
    }
}

public struct StartFocusIntent: AppIntent {
    public static let title: LocalizedStringResource = "Start Focus Session"
    public static let description = IntentDescription("Starts a ScrollBreak study block and enables distraction blocking.")
    public static let openAppWhenRun: Bool = true

    @Parameter(title: "Duration", default: .twentyFive)
    public var duration: FocusDurationOption

    @Parameter(title: "Task")
    public var taskTitle: String?

    @Parameter(title: "Objective")
    public var objective: String?

    @Parameter(title: "Strict Mode", default: false)
    public var strictMode: Bool

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = Date()
        let engine = FocusSessionEngine()
        var snapshot = LocalStateStore.shared.loadSnapshot()

        if let existing = snapshot.activeSession, existing.isEnforcingBlock {
            let mins = Int(ceil(existing.remainingSeconds(at: now) / 60))
            return .result(dialog: "A ScrollBreak focus session is already running with \(mins) minutes remaining.")
        }

        let session = try engine.startSession(
            in: &snapshot,
            preset: duration.preset,
            title: taskTitle ?? "Study Focus",
            taskTitle: taskTitle,
            objective: objective,
            strictMode: strictMode,
            at: now
        )
        LocalStateStore.shared.saveSnapshot(snapshot, at: now)
        NotificationCenter.default.post(name: .scrollBreakExternalStateDidChange, object: nil)

        #if os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif

        return .result(dialog: "Started \(duration.preset.minutes)-minute ScrollBreak session: \(session.title).")
    }
}

public enum BreakDurationOption: String, AppEnum, Sendable {
    case ten = "10"
    case fifteen = "15"
    case twenty = "20"
    case thirty = "30"

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Break Duration")
    public static let caseDisplayRepresentations: [BreakDurationOption: DisplayRepresentation] = [
        .ten: "10 minutes (Rest)",
        .fifteen: "15 minutes (Meal)",
        .twenty: "20 minutes (Eating)",
        .thirty: "30 minutes (Long Break)"
    ]

    var minutes: Int {
        Int(rawValue) ?? 15
    }
}

public struct TakeBreakIntent: AppIntent {
    public static let title: LocalizedStringResource = "Take Eating/Resting Break"
    public static let description = IntentDescription("Pauses your study timer for a break and temporarily unlocks YouTube while keeping Instagram and TikTok blocked.")
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "Break Length", default: .fifteen)
    public var duration: BreakDurationOption

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = Date()
        var snapshot = LocalStateStore.shared.loadSnapshot()
        try FocusSessionEngine().startBreak(
            in: &snapshot,
            minutes: duration.minutes,
            reason: "Eating / Resting Break",
            at: now
        )
        LocalStateStore.shared.saveSnapshot(snapshot, at: now)
        NotificationCenter.default.post(name: .scrollBreakExternalStateDidChange, object: nil)
        #if os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        return .result(dialog: "Started a \(duration.minutes)-minute break. YouTube is now open while Instagram & TikTok stay blocked.")
    }
}

public struct PauseFocusIntent: AppIntent {
    public static let title: LocalizedStringResource = "Pause Focus Session"
    public static let description = IntentDescription("Pauses your active ScrollBreak timer while keeping distraction shields active.")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = Date()
        var snapshot = LocalStateStore.shared.loadSnapshot()
        try FocusSessionEngine().pauseSession(in: &snapshot, at: now)
        LocalStateStore.shared.saveSnapshot(snapshot, at: now)
        NotificationCenter.default.post(name: .scrollBreakExternalStateDidChange, object: nil)
        #if os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        return .result(dialog: "ScrollBreak focus timer paused. Blocking remains active.")
    }
}

public struct ResumeFocusIntent: AppIntent {
    public static let title: LocalizedStringResource = "Resume Focus Session"
    public static let description = IntentDescription("Resumes a paused ScrollBreak focus session.")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = Date()
        let engine = FocusSessionEngine()
        var snapshot = LocalStateStore.shared.loadSnapshot()
        if snapshot.activeSession?.status == .onBreak {
            try engine.endBreak(in: &snapshot, at: now)
        } else {
            try engine.resumeSession(in: &snapshot, at: now)
        }
        LocalStateStore.shared.saveSnapshot(snapshot, at: now)
        NotificationCenter.default.post(name: .scrollBreakExternalStateDidChange, object: nil)
        #if os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        return .result(dialog: "Resumed your ScrollBreak focus session.")
    }
}

public struct IsFocusActiveIntent: AppIntent {
    public static let title: LocalizedStringResource = "Is ScrollBreak Blocking Active"
    public static let description = IntentDescription("Returns True when a ScrollBreak focus session or study schedule is currently active. Ideal for Shortcuts app-open automations.")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let now = Date()
        let engine = FocusSessionEngine()
        var snapshot = LocalStateStore.shared.loadSnapshot()
        engine.reconcile(snapshot: &snapshot, at: now)
        let active = engine.isBlockingCurrentlyActive(in: snapshot, at: now)
        if active {
            engine.markPendingChallenge(in: &snapshot, appName: "Instagram / TikTok", at: now)
            LocalStateStore.shared.saveSnapshot(snapshot, at: now)
            return .result(value: true, dialog: "Yes, ScrollBreak focus protection is active.")
        } else if engine.isScrollPassActive(in: snapshot, at: now) {
            return .result(value: false, dialog: "No, your temporary 5-minute Scroll Pass is active.")
        } else {
            return .result(value: false, dialog: "No, ScrollBreak is currently in standby.")
        }
    }
}

public struct IsYouTubeBlockedIntent: AppIntent {
    public static let title: LocalizedStringResource = "Is YouTube Blocking Active"
    public static let description = IntentDescription("Returns True during study focus sessions/schedules and False during Eating/Resting breaks or standby. Ideal for a YouTube app-open Shortcuts automation.")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let now = Date()
        let engine = FocusSessionEngine()
        var snapshot = LocalStateStore.shared.loadSnapshot()
        engine.reconcile(snapshot: &snapshot, at: now)
        let blocked = engine.isYouTubeBlockingActive(in: snapshot, at: now)
        if blocked {
            engine.markPendingChallenge(in: &snapshot, appName: "YouTube", at: now)
            LocalStateStore.shared.saveSnapshot(snapshot, at: now)
            return .result(value: true, dialog: "Yes, YouTube is blocked during your study session.")
        } else {
            return .result(value: false, dialog: "No, YouTube is allowed right now.")
        }
    }
}

public struct OpenScrollChallengeIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open German Scroll Challenge"
    public static let description = IntentDescription("Opens ScrollBreak directly into the 5-question German word exercise to earn a 5-minute Scroll Pass.")
    public static let openAppWhenRun: Bool = true

    @Parameter(title: "App Name")
    public var appName: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = Date()
        let engine = FocusSessionEngine()
        var snapshot = LocalStateStore.shared.loadSnapshot()
        engine.reconcile(snapshot: &snapshot, at: now)
        engine.markPendingChallenge(in: &snapshot, appName: appName ?? "Social App", at: now)
        LocalStateStore.shared.saveSnapshot(snapshot, at: now)
        NotificationCenter.default.post(name: .scrollBreakExternalStateDidChange, object: nil)
        return .result(dialog: "Opening the German word exercise in ScrollBreak.")
    }
}

public struct GetFocusStatusIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get ScrollBreak Status"
    public static let description = IntentDescription("Reports your active focus countdown and today's focused minutes.")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = Date()
        var snapshot = LocalStateStore.shared.loadSnapshot()
        FocusSessionEngine().reconcile(snapshot: &snapshot, at: now)
        let summary = StatisticsAggregator().summarize(snapshot: snapshot, referenceDate: now)

        if let active = snapshot.activeSession, active.isEnforcingBlock {
            let mins = Int(ceil(active.remainingSeconds(at: now) / 60))
            return .result(dialog: "\(active.title) is active with \(mins) minutes remaining. You have focused \(summary.todayFocusedMinutes) minutes today.")
        } else {
            return .result(dialog: "No active focus session. You have focused \(summary.todayFocusedMinutes) minutes today and blocked \(summary.todayBlockedAttempts) distracting attempts.")
        }
    }
}

public struct ScrollBreakShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartFocusIntent(),
            phrases: [
                "Start focus in \(.applicationName)",
                "Start studying with \(.applicationName)"
            ],
            shortTitle: "Start Focus",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: PauseFocusIntent(),
            phrases: [
                "Pause focus in \(.applicationName)"
            ],
            shortTitle: "Pause Focus",
            systemImageName: "pause.circle"
        )
        AppShortcut(
            intent: GetFocusStatusIntent(),
            phrases: [
                "Check focus status in \(.applicationName)"
            ],
            shortTitle: "Focus Status",
            systemImageName: "shield.lefthalf.filled"
        )
        AppShortcut(
            intent: IsFocusActiveIntent(),
            phrases: [
                "Is blocking active in \(.applicationName)"
            ],
            shortTitle: "Is Blocking Active",
            systemImageName: "checkmark.shield"
        )
        AppShortcut(
            intent: IsYouTubeBlockedIntent(),
            phrases: [
                "Is YouTube blocked in \(.applicationName)"
            ],
            shortTitle: "Is YouTube Blocked",
            systemImageName: "play.slash"
        )
        AppShortcut(
            intent: TakeBreakIntent(),
            phrases: [
                "Take a break in \(.applicationName)",
                "Start eating break in \(.applicationName)"
            ],
            shortTitle: "Take Break",
            systemImageName: "cup.and.saucer"
        )
        AppShortcut(
            intent: OpenScrollChallengeIntent(),
            phrases: [
                "Complete German challenge in \(.applicationName)",
                "Earn scroll pass in \(.applicationName)"
            ],
            shortTitle: "German Challenge",
            systemImageName: "character.book.closed"
        )
    }
}
