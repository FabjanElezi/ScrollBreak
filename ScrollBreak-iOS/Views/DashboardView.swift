import ScrollBreakCore
import SwiftUI

struct DashboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var store: ScrollBreakStore
    let openFocusTab: () -> Void
    let openBlockingTab: () -> Void

    @State private var selectedPreset: SessionPreset = .medium
    @State private var strictMode: Bool = false
    @State private var showSettings: Bool = false
    @State private var showFocusRitual: Bool = false
    @State private var showImportTasks: Bool = false

    private var stats: StatisticsSummary {
        store.statisticsSummary
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    headerSection
                    timerHeroCard
                    metricsRow
                    dailyProgressCard
                    DailyMissionsCard(
                        missions: store.missionProgress,
                        onToggleCustomMission: { id in store.toggleCustomMission(id) },
                        onAddMission: { title, kind, target in store.addDailyMission(title: title, kind: kind, targetValue: target) },
                        onDeleteMission: { id in store.deleteDailyMission(id) },
                        onClearCustomMissions: { store.clearCustomMissions() },
                        onStartMissionFocus: { mission in
                            if store.startFocusSession(forMission: mission) {
                                openFocusTab()
                            }
                        },
                        onImportTasks: {
                            showImportTasks = true
                        }
                    )
                    if let next = store.nextScheduledWindow, !store.isBlockingActive {
                        nextScheduleBanner(schedule: next.schedule, startDate: next.startDate)
                    }
                    if !ScreenTimeManager.isFreePersonalSigningBuild && (!store.screenTime.isAuthorized || !store.screenTime.hasSelectedTargets) {
                        setupReminderCard
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
            .background {
                ScrollBreakBackdropView(isBlockingActive: store.isBlockingActive)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("ScrollBreak")
                        .font(.headline.weight(.semibold))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.body.weight(.medium))
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsSheetView(store: store)
            }
            .sheet(isPresented: $showImportTasks) {
                ImportMarkdownTasksSheet { items, createMissions in
                    store.importParsedTasks(items, alsoCreateMissions: createMissions)
                }
            }
            .sheet(isPresented: $showFocusRitual) {
                FocusRitualSheet(
                    tasks: store.snapshot.studyTasks,
                    defaultPreset: selectedPreset,
                    defaultStrictMode: strictMode,
                    strictCommitmentMinutes: store.snapshot.preferences.strictModeCommitmentMinutes,
                    blockingSummary: ScreenTimeManager.isFreePersonalSigningBuild
                        ? "Protected via your Apple Shortcuts App-Open Automation (Instagram & TikTok)."
                        : (store.screenTime.hasSelectedTargets
                            ? "\(store.screenTime.selectedCount) app/category/domain target(s) shielded via Screen Time."
                            : "No apps selected yet. Tap Edit to pick Instagram or TikTok."),
                    onConfigureBlocking: { openBlockingTab() },
                    onSaveNewTask: { task in store.saveStudyTask(task) },
                    onDeleteTask: { id in store.deleteStudyTask(id) },
                    onStart: { preset, taskTitle, objective, strict in
                        store.startFocusSession(
                            preset: preset,
                            strictMode: strict,
                            title: taskTitle,
                            taskTitle: taskTitle,
                            objective: objective
                        )
                        openFocusTab()
                    }
                )
            }
            .onAppear {
                selectedPreset = store.snapshot.preferences.defaultSessionPreset
                strictMode = store.snapshot.preferences.strictModeDefault
            }
        }
    }

    private var headerSection: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(ScrollBreakTheme.greeting(for: store.now))
                    .font(.title2.weight(.semibold))
                Text(ScrollBreakTheme.formattedTodayDate(store.now))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            BlockingStatusPill(
                isBlocking: store.isBlockingActive,
                label: store.isScrollPassActive ? "Scroll Pass" : (store.isBlockingActive ? "Protected" : "Standby")
            )
        }
    }

    private var timerHeroCard: some View {
        VStack(spacing: 22) {
            if let active = store.activeSession, active.isEnforcingBlock {
                if active.status == .onBreak {
                    let breakRemaining = active.breakRemainingSeconds(at: store.now)
                    FocusRingView(
                        progress: min(1.0, max(0.05, breakRemaining / (15 * 60))),
                        primaryText: ScrollBreakTheme.formatCountdown(breakRemaining),
                        secondaryText: "Eating / Resting Break · YouTube Open",
                        isBlockingActive: true,
                        accentColor: ScrollBreakTheme.cooldownAmber,
                        size: 222
                    )
                } else {
                    let remaining = active.remainingSeconds(at: store.now)
                    let progress = active.progress(at: store.now)
                    FocusRingView(
                        progress: progress,
                        primaryText: ScrollBreakTheme.formatCountdown(remaining),
                        secondaryText: active.status == .paused ? "Paused · Shield Active" : active.title,
                        isBlockingActive: true,
                        accentColor: active.status == .cooldownPending ? ScrollBreakTheme.cooldownAmber : ScrollBreakTheme.activeGreen,
                        size: 222
                    )
                }

                Button {
                    openFocusTab()
                } label: {
                    Label("OPEN ACTIVE SESSION", systemImage: "timer")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.activeGreen)
            } else {
                FocusRingView(
                    progress: 1.0,
                    primaryText: "\(selectedPreset.minutes):00",
                    secondaryText: selectedPreset.subtitle,
                    isBlockingActive: store.isBlockingActive,
                    accentColor: ScrollBreakTheme.accent,
                    size: 222
                )

                SessionPresetPicker(selection: $selectedPreset)

                Toggle(isOn: $strictMode) {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.shield")
                            .foregroundStyle(strictMode ? ScrollBreakTheme.accent : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Strict Mode")
                                .font(.subheadline.weight(.medium))
                            Text("Locks early exit for \(min(selectedPreset.minutes, store.snapshot.preferences.strictModeCommitmentMinutes)) min")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .tint(ScrollBreakTheme.accent)

                Button {
                    withAnimation(.smooth) {
                        store.startFocusSession(preset: selectedPreset, strictMode: strictMode)
                    }
                    openFocusTab()
                } label: {
                    Label("START FOCUS", systemImage: "play.fill")
                        .font(.headline.weight(.bold))
                        .tracking(0.5)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)

                Button {
                    showFocusRitual = true
                } label: {
                    Label("Focus Ritual", systemImage: "sparkles")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassSecondaryButton()
            }

            Text(store.blockingStatusLabel)
                .font(.caption)
                .foregroundStyle(.secondary)

            if store.isScrollPassActive {
                Button {
                    store.endScrollPassEarly()
                } label: {
                    Label("Resume Blocking Now", systemImage: "shield.fill")
                        .font(.caption.weight(.semibold))
                }
                .liquidGlassSecondaryButton(tint: ScrollBreakTheme.activeGreen)
            }

            if store.snapshot.preferences.nearbySyncEnabled {
                HStack(spacing: 6) {
                    Image(systemName: store.nearbySync.connectedPeerNames.isEmpty ? "wifi" : "laptopcomputer.and.iphone")
                        .font(.caption2)
                        .foregroundStyle(store.nearbySync.connectedPeerNames.isEmpty ? Color.secondary : ScrollBreakTheme.activeGreen)
                    Text(store.nearbySync.statusDescription)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .scrollBreakCard(padding: 20, cornerRadius: 24)
    }

    private var metricsRow: some View {
        HStack(spacing: 12) {
            MetricCardView(
                title: "Focused Today",
                value: "\(stats.todayFocusedMinutes)m",
                subtitle: "\(stats.todayCompletedSessions) session\(stats.todayCompletedSessions == 1 ? "" : "s") completed",
                systemImage: "clock.fill",
                tint: ScrollBreakTheme.accent
            )

            MetricCardView(
                title: "Blocked Attempts",
                value: "\(stats.todayBlockedAttempts)",
                subtitle: "Shield interventions today",
                systemImage: "hand.raised.fill",
                tint: ScrollBreakTheme.activeGreen
            )
        }
    }

    private var dailyProgressCard: some View {
        let goal = store.snapshot.preferences.dailyFocusGoalMinutes
        let percent = Int((stats.dailyGoalProgress * 100).rounded())

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Daily Study Target")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(stats.todayFocusedMinutes) / \(goal) min (\(percent)%)")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(ScrollBreakTheme.elevatedSurface(for: colorScheme))
                    Capsule()
                        .fill(stats.dailyGoalProgress >= 1.0 ? ScrollBreakTheme.activeGreen : ScrollBreakTheme.accent)
                        .frame(width: max(6, geo.size.width * stats.dailyGoalProgress))
                        .animation(.smooth(duration: 0.4), value: stats.dailyGoalProgress)
                }
            }
            .frame(height: 8)
        }
        .scrollBreakCard(padding: 16)
    }

    private func nextScheduleBanner(schedule: FocusSchedule, startDate: Date) -> some View {
        let timeStr = DateFormatter.localizedString(from: startDate, dateStyle: .none, timeStyle: .short)
        return HStack(spacing: 12) {
            Image(systemName: "calendar.badge.clock")
                .foregroundStyle(ScrollBreakTheme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("Next schedule: \(schedule.name)")
                    .font(.subheadline.weight(.medium))
                Text("Starts at \(timeStr)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .scrollBreakCard(padding: 14)
    }

    private var setupReminderCard: some View {
        Button {
            openBlockingTab()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.shield")
                    .font(.title3)
                    .foregroundStyle(ScrollBreakTheme.cooldownAmber)
                VStack(alignment: .leading, spacing: 2) {
                    Text(!store.screenTime.isAuthorized ? "Screen Time Permission Required" : "Select Apps to Block")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Choose Instagram, TikTok, and distracting apps in Blocking.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .scrollBreakCard(padding: 14)
        }
        .buttonStyle(.plain)
    }
}
