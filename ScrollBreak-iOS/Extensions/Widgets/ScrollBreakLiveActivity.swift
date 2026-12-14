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
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: statusSymbol(context.state.status))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(statusColor(context.state.status))
                            Text(context.attributes.taskTitle ?? context.attributes.sessionTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        Text(statusLabel(context.state.status, strict: context.attributes.strictModeEnabled))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(statusColor(context.state.status))
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        countdownText(state: context.state)
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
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

                        if context.state.status == .active || context.state.status == .cooldownPending {
                            ProgressView(
                                timerInterval: context.state.startedAt...context.state.targetEndDate,
                                countsDown: true
                            )
                            .tint(statusColor(context.state.status))
                        } else {
                            ProgressView(value: context.state.progress)
                                .tint(statusColor(context.state.status))
                        }

                        HStack(spacing: 8) {
                            Button(intent: TogglePauseLiveActivityIntent()) {
                                Label(
                                    context.state.status == .paused ? "Resume" : "Pause",
                                    systemImage: context.state.status == .paused ? "play.fill" : "pause.fill"
                                )
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.white.opacity(0.14)))
                            }
                            .buttonStyle(.plain)

                            Link(destination: URL(string: "scrollbreak://focus")!) {
                                Label("Open", systemImage: "arrow.up.forward")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(statusColor(context.state.status).opacity(0.22)))
                                    .foregroundStyle(statusColor(context.state.status))
                            }

                            Spacer()

                            if context.attributes.blockedTargetCount > 0 {
                                Label("\(context.attributes.blockedTargetCount) shielded", systemImage: "hand.raised.shield.fill")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Image(systemName: statusSymbol(context.state.status))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(statusColor(context.state.status))
                    CompactProgressRing(state: context.state, tint: statusColor(context.state.status))
                }
            } compactTrailing: {
                countdownText(state: context.state)
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(minWidth: 38)
            } minimal: {
                ZStack {
                    CompactProgressRing(state: context.state, tint: statusColor(context.state.status))
                    Image(systemName: statusSymbol(context.state.status))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(statusColor(context.state.status))
                }
            }
            .widgetURL(URL(string: "scrollbreak://focus"))
            .keylineTint(statusColor(context.state.status))
        }
        .supplementalActivityFamilies([.small])
    }

    @ViewBuilder
    private func countdownText(state: ScrollBreakActivityAttributes.ContentState) -> some View {
        if state.status == .paused {
            Text(formatRemaining(state.remainingSecondsWhenPaused))
        } else if Date() >= state.targetEndDate {
            Text("00:00")
        } else {
            Text(timerInterval: Date()...state.targetEndDate, countsDown: true)
        }
    }

    private func statusSymbol(_ status: SessionStatus) -> String {
        switch status {
        case .paused: return "pause.fill"
        case .cooldownPending: return "clock.badge.exclamationmark"
        default: return "shield.lefthalf.filled"
        }
    }

    private func statusColor(_ status: SessionStatus) -> Color {
        switch status {
        case .paused: return Color(red: 0.357, green: 0.486, blue: 0.980)
        case .cooldownPending: return Color(red: 0.898, green: 0.663, blue: 0.235)
        default: return Color(red: 0.243, green: 0.812, blue: 0.557)
        }
    }

    private func statusLabel(_ status: SessionStatus, strict: Bool) -> String {
        switch status {
        case .paused: return "Paused · Shields Active"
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
    let tint: Color

    var body: some View {
        if state.status == .active || state.status == .cooldownPending, Date() < state.targetEndDate {
            ProgressView(
                timerInterval: state.startedAt...state.targetEndDate,
                countsDown: true
            ) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.circular)
            .tint(tint)
            .frame(width: 14, height: 14)
        } else {
            ProgressView(value: state.progress) {
                EmptyView()
            }
            .progressViewStyle(.circular)
            .tint(tint)
            .frame(width: 14, height: 14)
        }
    }
}

private struct LockScreenBannerView: View {
    let context: ActivityViewContext<ScrollBreakActivityAttributes>

    private var isCompletedByTime: Bool {
        context.state.status != .paused && Date() >= context.state.targetEndDate
    }

    private var accentColor: Color {
        switch context.state.status {
        case .paused: return Color(red: 0.357, green: 0.486, blue: 0.980)
        case .cooldownPending: return Color(red: 0.898, green: 0.663, blue: 0.235)
        default: return Color(red: 0.243, green: 0.812, blue: 0.557)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(
                        context.attributes.taskTitle ?? context.attributes.sessionTitle,
                        systemImage: isCompletedByTime ? "checkmark.circle.fill" : "shield.lefthalf.filled"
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
                    if context.state.status == .paused {
                        Text(formatRemaining(context.state.remainingSecondsWhenPaused))
                    } else if isCompletedByTime {
                        Text("Done")
                    } else {
                        Text(timerInterval: Date()...context.state.targetEndDate, countsDown: true)
                    }
                }
                .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
            }

            if let objective = context.attributes.objective, !objective.isEmpty {
                Label(objective, systemImage: "scope")
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.82))
                    .lineLimit(2)
            }

            if (context.state.status == .active || context.state.status == .cooldownPending) && !isCompletedByTime {
                ProgressView(
                    timerInterval: context.state.startedAt...context.state.targetEndDate,
                    countsDown: true
                )
                .tint(accentColor)
            } else {
                ProgressView(value: isCompletedByTime ? 1.0 : context.state.progress)
                    .tint(accentColor)
            }

            HStack(spacing: 10) {
                if context.attributes.blockedTargetCount > 0 {
                    Label(
                        "\(context.attributes.blockedTargetCount) app/site target\(context.attributes.blockedTargetCount == 1 ? "" : "s") shielded",
                        systemImage: "hand.raised.shield.fill"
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
                            context.state.status == .paused ? "Resume" : "Pause",
                            systemImage: context.state.status == .paused ? "play.fill" : "pause.fill"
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
        case .cooldownPending:
            return "Exit cooldown active"
        default:
            return context.attributes.strictModeEnabled ? "Strict Mode Active" : "Shielding Active"
        }
    }

    private func formatRemaining(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
