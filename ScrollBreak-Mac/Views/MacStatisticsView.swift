import Charts
import ScrollBreakCore
import SwiftUI

struct MacStatisticsView: View {
    @Bindable var store: MacScrollBreakStore

    private var summary: StatisticsSummary {
        store.statisticsSummary
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Statistics")
                    .font(.title2.weight(.semibold))

                HStack(spacing: 14) {
                    MetricCardView(
                        title: "Today Focus",
                        value: "\(summary.todayFocusedMinutes)m",
                        subtitle: "Goal: \(store.snapshot.preferences.dailyFocusGoalMinutes)m",
                        systemImage: "clock.fill",
                        tint: ScrollBreakTheme.accent
                    )
                    MetricCardView(
                        title: "Weekly Focus",
                        value: "\(summary.weeklyFocusedMinutes)m",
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
                    .frame(height: 240)
                }
                .scrollBreakCard(padding: 20)

                FocusHeatmapView(summary: summary)
                AnalyticsProvenanceCard()
            }
            .padding(28)
        }
    }
}
