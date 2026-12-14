import Charts
import ScrollBreakCore
import SwiftUI

struct StatisticsView: View {
    @Bindable var store: ScrollBreakStore

    private var summary: StatisticsSummary {
        store.statisticsSummary
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        MetricCardView(
                            title: "Today Focus",
                            value: "\(summary.todayFocusedMinutes)m",
                            subtitle: "Goal: \(store.snapshot.preferences.dailyFocusGoalMinutes)m",
                            systemImage: "clock.fill",
                            tint: ScrollBreakTheme.accent
                        )
                        MetricCardView(
                            title: "Weekly Focus",
                            value: formattedHoursMinutes(summary.weeklyFocusedMinutes),
                            subtitle: "Last 7 days",
                            systemImage: "calendar",
                            tint: ScrollBreakTheme.activeGreen
                        )
                        MetricCardView(
                            title: "Completed",
                            value: "\(summary.weeklyCompletedSessions)",
                            subtitle: "\(summary.todayCompletedSessions) today",
                            systemImage: "checkmark.circle.fill",
                            tint: ScrollBreakTheme.accent
                        )
                        MetricCardView(
                            title: "Blocked Attempts",
                            value: "\(summary.weeklyBlockedAttempts)",
                            subtitle: "\(summary.todayBlockedAttempts) today",
                            systemImage: "hand.raised.fill",
                            tint: ScrollBreakTheme.cooldownAmber
                        )
                    }

                    weeklyChartCard
                    FocusHeatmapView(summary: summary)
                    recentSessionsCard
                    AnalyticsProvenanceCard()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .background {
                ScrollBreakBackdropView(isBlockingActive: store.isBlockingActive)
            }
            .navigationTitle("Statistics")
        }
    }

    private var weeklyChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("7-Day Focus Trend (Minutes)")
                .font(.headline)

            Chart(summary.weeklyTrend) { point in
                BarMark(
                    x: .value("Day", point.dayLabel),
                    y: .value("Minutes", point.focusedMinutes)
                )
                .foregroundStyle(ScrollBreakTheme.accent.gradient)
                .cornerRadius(6)
            }
            .frame(height: 190)
            .chartYAxis {
                AxisMarks(position: .leading)
            }
        }
        .scrollBreakCard(padding: 18)
    }

    private var recentSessionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recent Sessions")
                .font(.headline)

            if store.snapshot.sessionHistory.isEmpty {
                Text("Completed and ended focus sessions will appear here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.snapshot.sessionHistory.prefix(6)) { session in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.title)
                                .font(.subheadline.weight(.medium))
                            Text(DateFormatter.localizedString(from: session.startedAt, dateStyle: .short, timeStyle: .short))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(Int(session.elapsedFocusedSeconds(at: session.endedAt ?? Date()) / 60))m")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                            Text(session.status == .completed ? "Completed" : "Ended Early")
                                .font(.caption2)
                                .foregroundStyle(session.status == .completed ? ScrollBreakTheme.activeGreen : ScrollBreakTheme.cooldownAmber)
                        }
                    }
                    if session.id != store.snapshot.sessionHistory.prefix(6).last?.id {
                        Divider()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 18)
    }

    private func formattedHoursMinutes(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h > 0 {
            return "\(h)h \(m)m"
        }
        return "\(m)m"
    }
}
