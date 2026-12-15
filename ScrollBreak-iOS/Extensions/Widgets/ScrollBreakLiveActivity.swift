import ActivityKit
import AppIntents
import ScrollBreakCore
import SwiftUI
import WidgetKit

struct ScrollBreakLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ScrollBreakActivityAttributes.self) { context in
            LockScreenBannerView(context: context)
                .activityBackgroundTint(Color(red: 0.051, green: 0.063, blue: 0.094).opacity(0.94))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let completed = isCompletedByTime(context)
            let range = effectiveTimerInterval(for: context)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: statusSymbol(context.state.status, completed: completed))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(statusColor(context.state.status, completed: completed))
                            Text(context.attributes.taskTitle ?? context.attributes.sessionTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        Text(statusLabel(context.state.status, strict: context.attributes.strictModeEnabled, completed: completed))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(statusColor(context.state.status, completed: completed))
                            .lineLimit(1)
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        countdownText(context: context, completed: completed)
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(completed ? statusColor(context.state.status, completed: true) : .white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text("\(context.attributes.totalMinutes)m block")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        if let objective = context.attributes.objective, !objective.isEmpty {
                            Label(objective, systemImage: "scope")
                                .font(.caption)
                                .foregroundStyle(Color.white.opacity(0.84))
                                .lineLimit(1)
                        }

                        if !completed && (context.state.status == .active || context.state.status == .cooldownPending) {
                            ProgressView(
                                timerInterval: range,
                                countsDown: true
                            )
                            .tint(statusColor(context.state.status, completed: false))
                        } else if context.state.status == .onBreak, let breakEnd = context.state.breakEndsAt, Date() < breakEnd {
                            let safeEnd = max(Date().addingTimeInterval(1), breakEnd)
                            let safeStart = min(Date(), safeEnd.addingTimeInterval(-1))
                            ProgressView(
                                timerInterval: safeStart...safeEnd,
                                countsDown: true
                            )
                            .tint(statusColor(.onBreak, completed: false))
                        } else {
                            ProgressView(value: completed ? 1.0 : clampedProgress(context.state.progress))
                                .tint(statusColor(context.state.status, completed: completed))
                        }

                        HStack(spacing: 8) {
                            if !completed {
                                Button(intent: TogglePauseLiveActivityIntent()) {
                                    Label(
                                        context.state.status == .onBreak ? "Resume Focus" : (context.state.status == .paused ? "Resume" : "Pause"),
                                        systemImage: (context.state.status == .paused || context.state.status == .onBreak) ? "play.fill" : "pause.fill"
                                    )
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(Color.white.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                            }

                            Link(destination: URL(string: "scrollbreak://focus")!) {
                                Label(completed ? "Complete in App" : "Open", systemImage: "arrow.up.forward")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(statusColor(context.state.status, completed: completed).opacity(0.22)))
                                    .foregroundStyle(statusColor(context.state.status, completed: completed))
                            }

                            Spacer()

                            if context.attributes.blockedTargetCount > 0 {
                                Label("\(context.attributes.blockedTargetCount) shielded", systemImage: "shield.lefthalf.filled")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                ZStack {
                    CompactProgressRing(
                        state: context.state,
                        interval: range,
                        completed: completed,
                        tint: statusColor(context.state.status, completed: completed)
                    )
                    Image(systemName: statusSymbol(context.state.status, completed: completed))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(statusColor(context.state.status, completed: completed))
                }
                .frame(width: 22, height: 22)
            } compactTrailing: {
                countdownText(context: context, completed: completed)
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(compactTrailingColor(status: context.state.status, completed: completed))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .multilineTextAlignment(.trailing)
                    .frame(minWidth: 34, maxWidth: 56, alignment: .trailing)
            } minimal: {
                ZStack {
                    CompactProgressRing(
                        state: context.state,
                        interval: range,
                        completed: completed,
                        tint: statusColor(context.state.status, completed: completed)
                    )
                    Image(systemName: statusSymbol(context.state.status, completed: completed))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(statusColor(context.state.status, completed: completed))
                }
                .frame(width: 22, height: 22)
            }
            .widgetURL(URL(string: "scrollbreak://focus"))
            .keylineTint(statusColor(context.state.status, completed: completed))
        }
        .supplementalActivityFamilies([.small])
    }

    private func isCompletedByTime(_ context: ActivityViewContext<ScrollBreakActivityAttributes>) -> Bool {
        guard context.state.status != .paused && context.state.status != .onBreak else { return false }
        return context.isStale || Date() >= context.state.targetEndDate
    }

    private func effectiveTimerInterval(for context: ActivityViewContext<ScrollBreakActivityAttributes>) -> ClosedRange<Date> {
        let now = Date()
        let planned = TimeInterval(max(1, context.attributes.totalMinutes) * 60)
        let safeEnd = max(now.addingTimeInterval(1), context.state.targetEndDate)
        let anchoredStart = safeEnd.addingTimeInterval(-planned)
        let safeStart = min(anchoredStart, safeEnd.addingTimeInterval(-1))
        return safeStart...safeEnd
    }

    private func clampedProgress(_ progress: Double) -> Double {
        min(1.0, max(0.0, progress))
    }

    @ViewBuilder
    private func countdownText(
        context: ActivityViewContext<ScrollBreakActivityAttributes>,
        completed: Bool
    ) -> some View {
        let now = Date()
        if context.state.status == .onBreak {
            if let breakEnd = context.state.breakEndsAt, breakEnd > now {
                let safeEnd = max(now.addingTimeInterval(1), breakEnd)
                Text(timerInterval: now...safeEnd, countsDown: true)
            } else {
                Text("00:00")
            }
        } else if context.state.status == .paused {
            Text(formatRemaining(context.state.remainingSecondsWhenPaused))
        } else if completed || now >= context.state.targetEndDate {
            Text("Done")
        } else {
            let safeEnd = max(now.addingTimeInterval(1), context.state.targetEndDate)
            Text(timerInterval: now...safeEnd, countsDown: true)
        }
    }

    private func compactTrailingColor(status: SessionStatus, completed: Bool) -> Color {
        if completed {
            return Color(red: 0.243, green: 0.812, blue: 0.557)
        }
        if status == .paused {
            return Color(red: 0.357, green: 0.486, blue: 0.980)
        }
        if status == .onBreak {
            return Color(red: 0.898, green: 0.663, blue: 0.235)
        }
        return .white
    }

    private func statusSymbol(_ status: SessionStatus, completed: Bool) -> String {
        if completed { return "checkmark" }
        switch status {
        case .paused: return "pause.fill"
        case .onBreak: return "cup.and.saucer.fill"
        case .cooldownPending: return "clock.badge.exclamationmark"
        default: return "shield.lefthalf.filled"
        }
    }

    private func statusColor(_ status: SessionStatus, completed: Bool) -> Color {
        if completed { return Color(red: 0.243, green: 0.812, blue: 0.557) }
        switch status {
        case .paused: return Color(red: 0.357, green: 0.486, blue: 0.980)
        case .onBreak, .cooldownPending: return Color(red: 0.898, green: 0.663, blue: 0.235)
        default: return Color(red: 0.243, green: 0.812, blue: 0.557)
        }
    }

    private func statusLabel(_ status: SessionStatus, strict: Bool, completed: Bool) -> String {
        if completed { return "Focus Complete" }
        switch status {
        case .paused: return "Paused · Shields Active"
        case .onBreak: return "Break · YouTube Open"
        case .cooldownPending: return "Cooldown Active"
        default: return strict ? "Strict Mode · Protected" : "Focus Active"
        }
    }

    private func formatRemaining(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private struct CompactProgressRing: View {
    let state: ScrollBreakActivityAttributes.ContentState
    let interval: ClosedRange<Date>
    let completed: Bool
    let tint: Color

    var body: some View {
        if !completed && (state.status == .active || state.status == .cooldownPending) && Date() < state.targetEndDate {
            ProgressView(
                timerInterval: interval,
                countsDown: true
            ) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .labelsHidden()
            .progressViewStyle(.circular)
            .tint(tint)
            .frame(width: 20, height: 20)
        } else {
            Gauge(value: completed ? 1.0 : min(1.0, max(0.0, state.progress))) {
                EmptyView()
            }
            .labelsHidden()
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(tint)
            .frame(width: 20, height: 20)
        }
    }
}

private struct LockScreenBannerView: View {
    let context: ActivityViewContext<ScrollBreakActivityAttributes>

    private var isCompletedByTime: Bool {
        context.state.status != .paused && context.state.status != .onBreak && (context.isStale || Date() >= context.state.targetEndDate)
    }

    private var effectiveRange: ClosedRange<Date> {
        let now = Date()
        let planned = TimeInterval(max(1, context.attributes.totalMinutes) * 60)
        let safeEnd = max(now.addingTimeInterval(1), context.state.targetEndDate)
        let safeStart = min(safeEnd.addingTimeInterval(-planned), safeEnd.addingTimeInterval(-1))
        return safeStart...safeEnd
    }

    private var accentColor: Color {
        if isCompletedByTime {
            return Color(red: 0.243, green: 0.812, blue: 0.557)
        }
        switch context.state.status {
        case .paused: return Color(red: 0.357, green: 0.486, blue: 0.980)
        case .onBreak, .cooldownPending: return Color(red: 0.898, green: 0.663, blue: 0.235)
        default: return Color(red: 0.243, green: 0.812, blue: 0.557)
        }
    }

    var body: some View {
        let now = Date()

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(
                        context.attributes.taskTitle ?? context.attributes.sessionTitle,
                        systemImage: isCompletedByTime ? "checkmark.circle.fill" : (context.state.status == .onBreak ? "cup.and.saucer.fill" : "shield.lefthalf.filled")
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                    Text(statusHeadline)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(accentColor)
                }

                Spacer()

                Group {
                    if context.state.status == .onBreak {
                        if let breakEnd = context.state.breakEndsAt, breakEnd > now {
                            let safeEnd = max(now.addingTimeInterval(1), breakEnd)
                            Text(timerInterval: now...safeEnd, countsDown: true)
                        } else {
                            Text("00:00")
                        }
                    } else if context.state.status == .paused {
                        Text(formatRemaining(context.state.remainingSecondsWhenPaused))
                    } else if isCompletedByTime || now >= context.state.targetEndDate {
                        Text("Done")
                    } else {
                        let safeEnd = max(now.addingTimeInterval(1), context.state.targetEndDate)
                        Text(timerInterval: now...safeEnd, countsDown: true)
                    }
                }
                .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }

            if let objective = context.attributes.objective, !objective.isEmpty {
                Label(objective, systemImage: "scope")
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.82))
                    .lineLimit(2)
            }

            if !isCompletedByTime && (context.state.status == .active || context.state.status == .cooldownPending) {
                ProgressView(
                    timerInterval: effectiveRange,
                    countsDown: true
                )
                .tint(accentColor)
            } else {
                ProgressView(value: isCompletedByTime ? 1.0 : min(1.0, max(0.0, context.state.progress)))
                    .tint(accentColor)
            }

            HStack(spacing: 10) {
                if context.attributes.blockedTargetCount > 0 {
                    Label(
                        "\(context.attributes.blockedTargetCount) app/site target\(context.attributes.blockedTargetCount == 1 ? "" : "s") shielded",
                        systemImage: "shield.lefthalf.filled"
                    )
                    .font(.caption2)
                    .foregroundStyle(Color.white.opacity(0.72))
                } else {
                    Text("ScrollBreak Focus")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.72))
                }

                if context.state.blockedAttempts > 0 {
                    Text("· \(context.state.blockedAttempts) blocked")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accentColor)
                }

                Spacer()

                if !isCompletedByTime {
                    Button(intent: TogglePauseLiveActivityIntent()) {
                        Label(
                            context.state.status == .onBreak ? "Resume Focus" : (context.state.status == .paused ? "Resume" : "Pause"),
                            systemImage: (context.state.status == .paused || context.state.status == .onBreak) ? "play.fill" : "pause.fill"
                        )
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
    }

    private var statusHeadline: String {
        if isCompletedByTime {
            return "Focus block complete · Open ScrollBreak to finish"
        }
        switch context.state.status {
        case .paused:
            return "Paused · Apps stay shielded"
        case .onBreak:
            return "Eating / Resting Break · YouTube Unlocked"
        case .cooldownPending:
            return "Exit cooldown active"
        default:
            return context.attributes.strictModeEnabled ? "Strict Mode Active" : "Focus Active"
        }
    }

    private func formatRemaining(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
