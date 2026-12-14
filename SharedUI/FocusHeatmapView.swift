import ScrollBreakCore
import SwiftUI

/// 12-week (84-day) focus consistency calendar heatmap with clear data provenance.
public struct FocusHeatmapView: View {
    @Environment(\.colorScheme) private var colorScheme
    public let summary: StatisticsSummary
    @State private var selectedDay: HeatmapDay?

    public init(summary: StatisticsSummary) {
        self.summary = summary
    }

    private var columns: [[HeatmapDay]] {
        let days = summary.heatmapDays
        var result: [[HeatmapDay]] = []
        var idx = 0
        while idx < days.count {
            let end = min(days.count, idx + 7)
            result.append(Array(days[idx..<end]))
            idx = end
        }
        return result
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Consistency Heatmap")
                        .font(.headline)
                    Text("Last 12 weeks · \(summary.activeStudyDaysLast30) active days in last 30d")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if summary.currentConsistencyDays > 0 {
                    Label("\(summary.currentConsistencyDays)d streak", systemImage: "flame")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ScrollBreakTheme.activeGreen)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .liquidGlassCapsule(tint: ScrollBreakTheme.activeGreen)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(Array(columns.enumerated()), id: \.offset) { _, week in
                        VStack(spacing: 5) {
                            ForEach(week) { day in
                                Button {
                                    selectedDay = day
                                } label: {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(color(for: day.intensityLevel))
                                        .frame(width: 16, height: 16)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                .stroke(
                                                    selectedDay?.id == day.id ? Color.primary : Color.clear,
                                                    lineWidth: 1.2
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(day.dateKey): \(day.focusedMinutes) minutes")
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            HStack {
                if let selected = selectedDay {
                    Text("\(selected.dateKey): \(selected.focusedMinutes)m · \(selected.completedSessions) sessions · \(selected.blockedAttempts) blocked")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Tap a day cell to inspect focus details.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 4) {
                    Text("Less")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    ForEach(0..<5, id: \.self) { level in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(color(for: level))
                            .frame(width: 10, height: 10)
                    }
                    Text("More")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .scrollBreakCard(padding: 18)
    }

    private func color(for intensity: Int) -> Color {
        switch intensity {
        case 1: return ScrollBreakTheme.accent.opacity(0.30)
        case 2: return ScrollBreakTheme.accent.opacity(0.55)
        case 3: return ScrollBreakTheme.activeGreen.opacity(0.68)
        case 4: return ScrollBreakTheme.activeGreen
        default: return ScrollBreakTheme.elevatedSurface(for: colorScheme)
        }
    }
}

/// Honest data provenance card separating ScrollBreak session/shield telemetry from system-wide Screen Time data.
public struct AnalyticsProvenanceCard: View {
    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("About These Metrics", systemImage: "info.circle")
                .font(.subheadline.weight(.semibold))
            Text("Focus minutes, completed blocks, consistency days, and blocked attempts reflect sessions, Screen Time shields, and browser rules recorded by ScrollBreak.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Raw device-wide app usage outside ScrollBreak sessions is not read unless a DeviceActivityReport extension is configured with Apple’s approved Family Controls entitlement.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 16)
    }
}
