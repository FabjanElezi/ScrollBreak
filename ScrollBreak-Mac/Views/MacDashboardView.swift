import ScrollBreakCore
import SwiftUI

struct MacDashboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var store: MacScrollBreakStore
    let openFocus: () -> Void
    let openWebsites: () -> Void

    @State private var selectedPreset: SessionPreset = .medium
    @State private var strictMode: Bool = false
    @State private var showFocusRitual: Bool = false
    @State private var showImportTasks: Bool = false

    private var stats: StatisticsSummary {
        store.statisticsSummary
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ScrollBreakTheme.greeting(for: store.now))
                            .font(.largeTitle.weight(.semibold))
                        Text(ScrollBreakTheme.formattedTodayDate(store.now))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    BlockingStatusPill(
                        isBlocking: store.isBlockingActive,
                        label: store.blockingStatusLabel
                    )
                }

                HStack(alignment: .top, spacing: 20) {
                    timerCard
                        .frame(maxWidth: 420)

                    VStack(spacing: 16) {
                        HStack(spacing: 14) {
                            MetricCardView(
                                title: "Focused Today",
                                value: "\(stats.todayFocusedMinutes)m",
                                subtitle: "\(stats.todayCompletedSessions) completed",
                                systemImage: "clock.fill",
                                tint: ScrollBreakTheme.accent
                            )
                            MetricCardView(
                                title: "Blocked Attempts",
                                value: "\(stats.todayBlockedAttempts)",
                                subtitle: "Safari & Chrome blocks",
                                systemImage: "hand.raised.fill",
                                tint: ScrollBreakTheme.activeGreen
                            )
                        }

                        dailyGoalCard
                        DailyMissionsCard(
                            missions: store.missionProgress,
                            onToggleCustomMission: { id in store.toggleCustomMission(id) },
                            onAddMission: { title, kind, target in store.addDailyMission(title: title, kind: kind, targetValue: target) },
                            onDeleteMission: { id in store.deleteDailyMission(id) },
                            onClearCustomMissions: { store.clearCustomMissions() },
                            onStartMissionFocus: { mission in
                                if store.startFocusSession(forMission: mission) {
                                    openFocus()
                                }
                            },
                            onImportTasks: {
                                showImportTasks = true
                            }
                        )
                        extensionQuickStatusCard
                    }
                }
            }
            .padding(28)
        }
        .sheet(isPresented: $showImportTasks) {
            ImportMarkdownTasksSheet { items, createMissions in
                store.importParsedTasks(items, alsoCreateMissions: createMissions)
            }
        }
        .sheet(isPresented: $showFocusRitual) {
            let domains = store.snapshot.blockedDomains.filter(\.isEnabled).map(\.domain).joined(separator: ", ")
            FocusRitualSheet(
                tasks: store.snapshot.studyTasks,
                defaultPreset: selectedPreset,
                defaultStrictMode: strictMode,
                strictCommitmentMinutes: store.snapshot.preferences.strictModeCommitmentMinutes,
                blockingSummary: domains.isEmpty
                    ? "No websites enabled in Website Blocking."
                    : "Blocking \(domains) in connected browsers.",
                onConfigureBlocking: { openWebsites() },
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
                    openFocus()
                }
            )
        }
        .onAppear {
            selectedPreset = store.snapshot.preferences.defaultSessionPreset
            strictMode = store.snapshot.preferences.strictModeDefault
            store.refreshFromDiskAndExtensions()
        }
    }

    private var timerCard: some View {
        VStack(spacing: 20) {
            if let active = store.activeSession, active.isEnforcingBlock {
                if active.status == .onBreak {
                    let breakRemaining = active.breakRemainingSeconds(at: store.now)
                    FocusRingView(
                        progress: min(1.0, max(0.05, breakRemaining / (15 * 60))),
                        primaryText: ScrollBreakTheme.formatCountdown(breakRemaining),
                        secondaryText: "Eating / Resting Break · YouTube Open",
                        isBlockingActive: true,
                        accentColor: ScrollBreakTheme.cooldownAmber,
                        size: 214
                    )
                } else {
                    FocusRingView(
                        progress: active.progress(at: store.now),
                        primaryText: ScrollBreakTheme.formatCountdown(active.remainingSeconds(at: store.now)),
                        secondaryText: active.status == .paused ? "Paused · Sites Blocked" : active.title,
                        isBlockingActive: true,
                        accentColor: active.status == .cooldownPending ? ScrollBreakTheme.cooldownAmber : ScrollBreakTheme.activeGreen,
                        size: 214
                    )
                }

                Button {
                    openFocus()
                } label: {
                    Label("OPEN FOCUS SESSION", systemImage: "timer")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.activeGreen)
            } else {
                FocusRingView(
                    progress: 1.0,
                    primaryText: "\(selectedPreset.minutes):00",
                    secondaryText: selectedPreset.subtitle,
                    isBlockingActive: store.isBlockingActive,
                    accentColor: ScrollBreakTheme.accent,
                    size: 214
                )

                SessionPresetPicker(selection: $selectedPreset)

                Toggle(isOn: $strictMode) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Strict Mode")
                            .font(.subheadline.weight(.medium))
                        Text("Locks early exit for \(min(selectedPreset.minutes, store.snapshot.preferences.strictModeCommitmentMinutes)) min")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(ScrollBreakTheme.accent)

                Button {
                    withAnimation(.smooth) {
                        store.startFocusSession(preset: selectedPreset, strictMode: strictMode)
                    }
                    openFocus()
                } label: {
                    Label("START FOCUS", systemImage: "play.fill")
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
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

            if store.isScrollPassActive {
                HStack(spacing: 10) {
                    Image(systemName: "character.book.closed")
                        .foregroundStyle(ScrollBreakTheme.cooldownAmber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scroll Pass Active · \(ScrollBreakTheme.formatCountdown(store.scrollPassRemainingSeconds))")
                            .font(.subheadline.weight(.semibold))
                        Text("Sites are temporarily unlocked until this pass ends.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Resume Blocking") {
                        store.endScrollPassEarly()
                    }
                    .liquidGlassSecondaryButton(tint: ScrollBreakTheme.activeGreen)
                }
                .scrollBreakCard(padding: 12)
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
        .scrollBreakCard(padding: 22, cornerRadius: 24)
    }

    private var dailyGoalCard: some View {
        let goal = store.snapshot.preferences.dailyFocusGoalMinutes
        let percent = Int((stats.dailyGoalProgress * 100).rounded())

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Daily Study Target")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(stats.todayFocusedMinutes) / \(goal) min (\(percent)%)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(ScrollBreakTheme.elevatedSurface(for: colorScheme))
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

    private var extensionQuickStatusCard: some View {
        let chromeStatus = store.browserBridge.chromeStatusSummary(
            lastHeartbeat: store.snapshot.lastChromeHeartbeat,
            now: store.now
        )

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Browser Enforcement")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Manage Extensions") {
                    openWebsites()
                }
                .font(.caption.weight(.semibold))
                .liquidGlassSecondaryButton()
            }

            HStack(spacing: 12) {
                statusRow(
                    title: "Safari Extension",
                    detail: store.browserBridge.safariStatus.label,
                    active: store.browserBridge.safariStatus.isReady
                )
                Divider().frame(height: 30)
                statusRow(
                    title: "Chrome Extension",
                    detail: chromeStatus.description,
                    active: chromeStatus.connected
                )
            }
        }
        .scrollBreakCard(padding: 16)
    }

    private func statusRow(title: String, detail: String, active: Bool) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(active ? ScrollBreakTheme.activeGreen : ScrollBreakTheme.cooldownAmber)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
