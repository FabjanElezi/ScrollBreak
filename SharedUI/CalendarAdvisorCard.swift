import ScrollBreakCore
import SwiftUI

/// Displays privacy-preserving Apple Calendar busyness analysis and suggested study windows.
public struct CalendarAdvisorCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var calendarService: CalendarAccessService
    public let existingSchedules: [FocusSchedule]
    public let hasActiveSession: Bool
    public let onScheduleSuggestion: (FocusSchedule) -> Void
    public let onStartSuggestedSession: ((SessionPreset, String) -> Void)?

    @State private var showCalendarFilter = false

    public init(
        calendarService: CalendarAccessService,
        existingSchedules: [FocusSchedule],
        hasActiveSession: Bool,
        onScheduleSuggestion: @escaping (FocusSchedule) -> Void,
        onStartSuggestedSession: ((SessionPreset, String) -> Void)? = nil
    ) {
        self.calendarService = calendarService
        self.existingSchedules = existingSchedules
        self.hasActiveSession = hasActiveSession
        self.onScheduleSuggestion = onScheduleSuggestion
        self.onStartSuggestedSession = onStartSuggestedSession
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerRow

            switch calendarService.permissionState {
            case .notDetermined:
                connectPrompt
            case .denied, .restricted, .unavailable:
                deniedView
            case .authorized:
                authorizedContent
            }

            if let err = calendarService.lastError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(ScrollBreakTheme.dangerCoral)
            }
        }
        .scrollBreakCard(padding: 18)
        .sheet(isPresented: $showCalendarFilter) {
            calendarFilterSheet
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Calendar Study Advisor", systemImage: "calendar.badge.checkmark")
                    .font(.headline)
                Text("Reads busy times locally to find open focus windows — never alters your calendar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if calendarService.permissionState == .authorized {
                HStack(spacing: 6) {
                    Button {
                        showCalendarFilter = true
                    } label: {
                        Label("\(calendarService.includedCalendarCount)/\(calendarService.calendars.count)", systemImage: "line.3.horizontal.decrease.circle")
                            .font(.caption.weight(.medium))
                    }
                    .liquidGlassSecondaryButton()
                    .accessibilityLabel("Filter calendars")

                    Button {
                        calendarService.analyzeSchedule()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                    .liquidGlassSecondaryButton()
                    .accessibilityLabel("Refresh calendar analysis")
                }
            }
        }
    }

    private var connectPrompt: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connect Apple Calendar so ScrollBreak can check how busy Today and Tomorrow look, skip all-day holidays and birthdays, and recommend realistic study sessions.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button {
                Task {
                    await calendarService.requestCalendarAccess()
                }
            } label: {
                Label("Connect Apple Calendar", systemImage: "calendar.badge.plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)
        }
    }

    private var deniedView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(calendarService.permissionState.label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ScrollBreakTheme.cooldownAmber)
            Text("Enable Calendar access for ScrollBreak in System Settings → Privacy & Security → Calendars, then tap Refresh.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Refresh Status") {
                calendarService.refreshPermissionAndAnalyzeIfAuthorized()
            }
            .font(.caption.weight(.semibold))
            .liquidGlassSecondaryButton()
        }
    }

    @ViewBuilder
    private var authorizedContent: some View {
        if let report = calendarService.report {
            HStack(spacing: 10) {
                dayBusyCard(report.todaySummary)
                dayBusyCard(report.tomorrowSummary)
            }

            if report.suggestions.isEmpty {
                Text("No 25+ minute study windows remain open today or tomorrow for the selected calendars.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Recommended Study Windows")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ForEach(report.suggestions.prefix(4)) { suggestion in
                        suggestionRow(suggestion)
                    }
                }
            }
        } else {
            Text("Analyzing your calendar...")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func dayBusyCard(_ summary: CalendarDaySummary) -> some View {
        let tint = levelColor(summary.level)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(summary.dayLabel)
                    .font(.caption.weight(.semibold))
                Spacer()
                Text(summary.level.rawValue)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(tint.opacity(0.18)))
                    .foregroundStyle(tint)
            }

            Text("\(formatMinutes(summary.busyMinutes)) busy · \(formatMinutes(summary.openStudyMinutes)) open")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ScrollBreakTheme.elevatedSurface(for: colorScheme))
        )
    }

    private func suggestionRow(_ suggestion: StudyWindowSuggestion) -> some View {
        let candidate = suggestion.toFocusSchedule()
        let alreadyScheduled = existingSchedules.contains {
            $0.startTime == candidate.startTime
                && $0.endTime == candidate.endTime
                && $0.weekdays == candidate.weekdays
        }

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("\(suggestion.dayLabel) · \(formatTimeRange(start: suggestion.startDate, end: suggestion.endDate))")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(suggestion.recommendedPreset.title)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(ScrollBreakTheme.accent.opacity(0.16)))
                        .foregroundStyle(ScrollBreakTheme.accent)
                }

                Text(suggestion.reason)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            if suggestion.dayLabel == "Today", !hasActiveSession, let onStartSuggestedSession {
                Button("Start") {
                    onStartSuggestedSession(suggestion.recommendedPreset, "Focused Study")
                }
                .font(.caption.weight(.semibold))
                .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)
            }

            Button {
                if !alreadyScheduled {
                    onScheduleSuggestion(candidate)
                }
            } label: {
                if alreadyScheduled {
                    Label("Added", systemImage: "checkmark")
                        .font(.caption.weight(.semibold))
                } else {
                    Text("Schedule")
                        .font(.caption.weight(.semibold))
                }
            }
            .liquidGlassSecondaryButton(tint: alreadyScheduled ? ScrollBreakTheme.activeGreen : nil)
            .disabled(alreadyScheduled)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ScrollBreakTheme.elevatedSurface(for: colorScheme))
        )
    }

    private var calendarFilterSheet: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(calendarService.calendars) { cal in
                        Toggle(isOn: Binding(
                            get: { cal.isIncluded },
                            set: { calendarService.setCalendarIncluded(cal.id, isIncluded: $0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(cal.title)
                                    .font(.subheadline)
                                Text(cal.sourceTitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tint(ScrollBreakTheme.accent)
                    }
                } header: {
                    Text("Calendars Included in Analysis")
                } footer: {
                    Text("All-day events, declined invites, and free-status items are always skipped automatically.")
                }
            }
            .navigationTitle("Select Calendars")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showCalendarFilter = false }
                }
            }
            #if os(macOS)
            .frame(minWidth: 380, minHeight: 360)
            #endif
        }
    }

    private func levelColor(_ level: BusynessLevel) -> Color {
        switch level {
        case .light: return ScrollBreakTheme.activeGreen
        case .balanced: return ScrollBreakTheme.accent
        case .busy: return ScrollBreakTheme.cooldownAmber
        case .packed: return ScrollBreakTheme.dangerCoral
        }
    }

    private func formatMinutes(_ mins: Int) -> String {
        let h = mins / 60
        let m = mins % 60
        if h > 0 && m > 0 { return "\(h)h \(m)m" }
        if h > 0 { return "\(h)h" }
        return "\(m)m"
    }

    private func formatTimeRange(start: Date, end: Date) -> String {
        let s = DateFormatter.localizedString(from: start, dateStyle: .none, timeStyle: .short)
        let e = DateFormatter.localizedString(from: end, dateStyle: .none, timeStyle: .short)
        return "\(s)–\(e)"
    }
}
