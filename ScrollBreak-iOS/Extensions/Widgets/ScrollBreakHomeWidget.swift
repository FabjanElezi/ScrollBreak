import ScrollBreakCore
import SwiftUI
import WidgetKit

struct ScrollBreakWidgetEntry: TimelineEntry {
    let date: Date
    let activeSession: FocusSession?
    let todayFocusedMinutes: Int
    let dailyGoalMinutes: Int
    let completedMissions: Int
    let totalMissions: Int
    let todayBlockedAttempts: Int
}

struct ScrollBreakWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> ScrollBreakWidgetEntry {
        ScrollBreakWidgetEntry(
            date: Date(),
            activeSession: nil,
            todayFocusedMinutes: 50,
            dailyGoalMinutes: 120,
            completedMissions: 1,
            totalMissions: 3,
            todayBlockedAttempts: 4
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (ScrollBreakWidgetEntry) -> Void) {
        completion(loadEntry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ScrollBreakWidgetEntry>) -> Void) {
        let now = Date()
        let entry = loadEntry(at: now)
        let nextRefresh: Date
        if let active = entry.activeSession, active.isEnforcingBlock, active.targetEndDate > now {
            nextRefresh = min(active.targetEndDate, now.addingTimeInterval(60 * 5))
        } else {
            nextRefresh = now.addingTimeInterval(60 * 15)
        }
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func loadEntry(at now: Date) -> ScrollBreakWidgetEntry {
        var snapshot = LocalStateStore.shared.loadSnapshot()
        FocusSessionEngine().reconcile(snapshot: &snapshot, at: now)
        let summary = StatisticsAggregator().summarize(snapshot: snapshot, referenceDate: now)
        let missions = DailyMissionEvaluator().evaluate(missions: snapshot.dailyMissions, snapshot: snapshot, at: now)
        return ScrollBreakWidgetEntry(
            date: now,
            activeSession: snapshot.activeSession,
            todayFocusedMinutes: summary.todayFocusedMinutes,
            dailyGoalMinutes: snapshot.preferences.dailyFocusGoalMinutes,
            completedMissions: missions.filter(\.isCompleted).count,
            totalMissions: missions.count,
            todayBlockedAttempts: summary.todayBlockedAttempts
        )
    }
}

struct ScrollBreakHomeWidget: Widget {
    let kind = "ScrollBreakHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ScrollBreakWidgetProvider()) { entry in
            ScrollBreakWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    Color(red: 0.047, green: 0.055, blue: 0.075)
                }
        }
        .configurationDisplayName("ScrollBreak Focus")
        .description("Track your daily focus goal, active countdown, and launch study blocks from Home Screen or Lock Screen.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

private struct ScrollBreakWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ScrollBreakWidgetEntry

    private var progress: Double {
        guard entry.dailyGoalMinutes > 0 else { return 0 }
        return min(1.0, Double(entry.todayFocusedMinutes) / Double(entry.dailyGoalMinutes))
    }

    private var isSessionRunning: Bool {
        entry.activeSession?.isEnforcingBlock == true
    }

    private var accentColor: Color {
        isSessionRunning
            ? Color(red: 0.243, green: 0.812, blue: 0.557)
            : Color(red: 0.357, green: 0.486, blue: 0.980)
    }

    var body: some View {
        switch family {
        case .systemSmall:
            smallView
                .widgetURL(URL(string: isSessionRunning ? "scrollbreak://focus" : "scrollbreak://ritual"))
        case .systemMedium:
            mediumView
        case .accessoryCircular:
            accessoryCircularView
                .widgetURL(URL(string: isSessionRunning ? "scrollbreak://focus" : "scrollbreak://ritual"))
        case .accessoryRectangular:
            accessoryRectangularView
                .widgetURL(URL(string: isSessionRunning ? "scrollbreak://focus" : "scrollbreak://ritual"))
        case .accessoryInline:
            accessoryInlineView
                .widgetURL(URL(string: isSessionRunning ? "scrollbreak://focus" : "scrollbreak://ritual"))
        @unknown default:
            smallView
        }
    }

    // MARK: - Home Screen Widgets

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: isSessionRunning ? "shield.lefthalf.filled" : "timer")
                    .foregroundStyle(accentColor)
                    .widgetAccentable()
                Spacer()
                Text("\(entry.completedMissions)/\(max(1, entry.totalMissions))")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let active = entry.activeSession, active.isEnforcingBlock {
                Text(active.taskTitle ?? active.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if active.status == .paused {
                    Text("Paused")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                } else {
                    let now = Date()
                    let safeEnd = max(now.addingTimeInterval(1), active.targetEndDate)
                    Text(timerInterval: now...safeEnd, countsDown: true)
                        .font(.title2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                }
            } else {
                Text("\(entry.todayFocusedMinutes)m")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("of \(entry.dailyGoalMinutes)m goal")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: progress)
                .tint(accentColor)
                .widgetAccentable()
        }
        .padding(4)
    }

    private var mediumView: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: isSessionRunning ? "shield.lefthalf.filled" : "circle.dashed.inset.filled")
                        .foregroundStyle(accentColor)
                        .widgetAccentable()
                    Text("ScrollBreak")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                if let active = entry.activeSession, active.isEnforcingBlock {
                    Text(active.taskTitle ?? active.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if active.status == .paused {
                        Text("Session Paused")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                    } else {
                        let now = Date()
                        let safeEnd = max(now.addingTimeInterval(1), active.targetEndDate)
                        Text(timerInterval: now...safeEnd, countsDown: true)
                            .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                    }
                } else {
                    #if FREE_PERSONAL_SIGNING
                    Text("Dynamic Island Live")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Home widgets require App Groups; use Dynamic Island & Shortcuts.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    #else
                    Text("\(entry.todayFocusedMinutes) / \(entry.dailyGoalMinutes) min")
                        .font(.headline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                    Text("\(entry.completedMissions) of \(entry.totalMissions) missions · \(entry.todayBlockedAttempts) blocked")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    #endif
                }

                Spacer()

                ProgressView(value: progress)
                    .tint(accentColor)
                    .widgetAccentable()
            }

            VStack(spacing: 8) {
                if isSessionRunning {
                    Link(destination: URL(string: "scrollbreak://focus")!) {
                        Label("Open", systemImage: "arrow.up.forward.app")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 12).fill(accentColor.opacity(0.22)))
                            .foregroundStyle(accentColor)
                            .widgetAccentable()
                    }
                } else {
                    Link(destination: URL(string: "scrollbreak://start?minutes=25")!) {
                        Label("25m Focus", systemImage: "play.fill")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 12).fill(accentColor))
                            .foregroundStyle(.white)
                            .widgetAccentable()
                    }

                    Link(destination: URL(string: "scrollbreak://ritual")!) {
                        Text("Focus Ritual")
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.10)))
                            .foregroundStyle(.white)
                    }
                }
            }
            .frame(width: 112)
        }
        .padding(4)
    }

    // MARK: - iOS Lock Screen Widgets

    private var accessoryCircularView: some View {
        Group {
            if let active = entry.activeSession, active.isEnforcingBlock, active.status != .paused, Date() < active.targetEndDate {
                Gauge(value: active.progress(at: entry.date)) {
                    Image(systemName: "shield.lefthalf.filled")
                        .widgetAccentable()
                } currentValueLabel: {
                    let now = Date()
                    let safeEnd = max(now.addingTimeInterval(1), active.targetEndDate)
                    Text(timerInterval: now...safeEnd, countsDown: true)
                        .font(.caption2.weight(.bold).monospacedDigit())
                }
                .gaugeStyle(.accessoryCircular)
            } else {
                Gauge(value: progress) {
                    Image(systemName: "timer")
                        .widgetAccentable()
                } currentValueLabel: {
                    Text("\(entry.todayFocusedMinutes)m")
                        .font(.caption2.weight(.bold).monospacedDigit())
                }
                .gaugeStyle(.accessoryCircular)
            }
        }
    }

    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let active = entry.activeSession, active.isEnforcingBlock {
                HStack(spacing: 4) {
                    Image(systemName: "shield.lefthalf.filled")
                        .widgetAccentable()
                    Text(active.taskTitle ?? active.title)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                if active.status == .paused {
                    Text("Paused · Shields Active")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    let now = Date()
                    let safeEnd = max(now.addingTimeInterval(1), active.targetEndDate)
                    let safeStart = min(active.startedAt, safeEnd.addingTimeInterval(-1))
                    Text(timerInterval: now...safeEnd, countsDown: true)
                        .font(.headline.weight(.bold).monospacedDigit())
                    ProgressView(
                        timerInterval: safeStart...safeEnd,
                        countsDown: true
                    )
                    .widgetAccentable()
                }
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                        .widgetAccentable()
                    Text("ScrollBreak")
                        .font(.caption.weight(.semibold))
                }
                Text("\(entry.todayFocusedMinutes)/\(entry.dailyGoalMinutes)m · \(entry.completedMissions)/\(entry.totalMissions) missions")
                    .font(.caption2)
                    .lineLimit(1)
                ProgressView(value: progress)
                    .widgetAccentable()
            }
        }
    }

    private var accessoryInlineView: some View {
        Group {
            if let active = entry.activeSession, active.isEnforcingBlock, active.status != .paused, Date() < active.targetEndDate {
                Label {
                    Text(timerInterval: Date()...active.targetEndDate, countsDown: true)
                } icon: {
                    Image(systemName: "shield.lefthalf.filled")
                }
            } else {
                Label("Focus \(entry.todayFocusedMinutes)/\(entry.dailyGoalMinutes)m", systemImage: "timer")
            }
        }
    }
}
