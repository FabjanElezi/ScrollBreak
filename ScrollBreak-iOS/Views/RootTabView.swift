import ScrollBreakCore
import SwiftUI

enum MainTab: Hashable {
    case dashboard
    case focus
    case blocking
    case schedule
    case statistics
}

struct RootTabView: View {
    @Bindable var store: ScrollBreakStore
    @Binding var externalSelectedTab: MainTab?
    @Binding var openRitualRequested: Bool
    @State private var selectedTab: MainTab = .dashboard
    @State private var showRitualSheet = false

    init(
        store: ScrollBreakStore,
        externalSelectedTab: Binding<MainTab?> = .constant(nil),
        openRitualRequested: Binding<Bool> = .constant(false)
    ) {
        self.store = store
        self._externalSelectedTab = externalSelectedTab
        self._openRitualRequested = openRitualRequested
    }

    private var showFloatingSessionAccessory: Bool {
        selectedTab != .focus && store.activeSession?.isEnforcingBlock == true
    }

    var body: some View {
        let baseTabView = TabView(selection: $selectedTab) {
            DashboardView(
                store: store,
                openFocusTab: { selectedTab = .focus },
                openBlockingTab: { selectedTab = .blocking }
            )
            .tabItem {
                Label("Dashboard", systemImage: "circle.dashed.inset.filled")
            }
            .tag(MainTab.dashboard)

            FocusSessionView(store: store, openBlockingTab: { selectedTab = .blocking })
                .tabItem {
                    Label("Focus", systemImage: "timer")
                }
                .tag(MainTab.focus)

            AppBlockingView(store: store)
                .tabItem {
                    Label("Blocking", systemImage: "checkmark.shield")
                }
                .tag(MainTab.blocking)

            ScheduleView(store: store, openFocusTab: { selectedTab = .focus })
                .tabItem {
                    Label("Schedule", systemImage: "calendar.badge.clock")
                }
                .tag(MainTab.schedule)

            StatisticsView(store: store)
                .tabItem {
                    Label("Statistics", systemImage: "chart.bar.xaxis")
                }
                .tag(MainTab.statistics)
        }
        .tint(ScrollBreakTheme.accent)
        .onChange(of: externalSelectedTab) { _, target in
            if let target {
                selectedTab = target
                externalSelectedTab = nil
            }
        }
        .onChange(of: openRitualRequested) { _, requested in
            if requested {
                showRitualSheet = true
                openRitualRequested = false
            }
        }
        .sheet(isPresented: $showRitualSheet) {
            FocusRitualSheet(
                tasks: store.snapshot.studyTasks,
                defaultPreset: store.snapshot.preferences.defaultSessionPreset,
                defaultStrictMode: store.snapshot.preferences.strictModeDefault,
                strictCommitmentMinutes: store.snapshot.preferences.strictModeCommitmentMinutes,
                blockingSummary: ScreenTimeManager.isFreePersonalSigningBuild
                    ? "Protected via your Apple Shortcuts App-Open Automation (Instagram & TikTok)."
                    : (store.screenTime.hasSelectedTargets
                        ? "\(store.screenTime.selectedCount) app/category/domain target(s) shielded via Screen Time."
                        : "No apps selected yet. Tap Edit to pick Instagram or TikTok."),
                onConfigureBlocking: { selectedTab = .blocking },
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
                    selectedTab = .focus
                }
            )
        }
        .sheet(
            isPresented: Binding(
                get: { store.pendingChallengeAppName != nil },
                set: { if !$0 { store.dismissScrollChallenge() } }
            )
        ) {
            ScrollInterventionSheet(
                session: store.activeSession,
                blockedAppName: store.pendingChallengeAppName,
                initialMode: .germanChallenge,
                scrollPassMinutes: 5,
                strictLockRemaining: store.activeSession?.strictUnlockDate.map { max(0, $0.timeIntervalSince(store.now)) },
                onReturnToStudy: {
                    store.recordIntervention(returnedToStudy: true)
                    store.dismissScrollChallenge()
                },
                onProceedToEndFlow: {
                    selectedTab = .focus
                    store.dismissScrollChallenge()
                },
                onUnlockScrollPass: {
                    store.grantScrollPass(minutes: 5)
                }
            )
        }

        if #available(iOS 26.1, *) {
            baseTabView
                .tabBarMinimizeBehavior(.onScrollDown)
                .tabViewBottomAccessory(isEnabled: showFloatingSessionAccessory) {
                    ActiveSessionAccessoryBar(store: store) {
                        withAnimation(.smooth) {
                            selectedTab = .focus
                        }
                    }
                }
        } else if #available(iOS 26.0, *) {
            baseTabView
                .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            baseTabView
        }
    }
}

/// Floating Liquid Glass bottom accessory bar rendered natively above the iPhone Tab Bar
/// when a focus session is active while viewing another tab.
@available(iOS 26.0, *)
private struct ActiveSessionAccessoryBar: View {
    @Bindable var store: ScrollBreakStore
    let onTap: () -> Void

    var body: some View {
        if let active = store.activeSession, active.isEnforcingBlock {
            Button(action: onTap) {
                HStack(spacing: 10) {
                    Image(systemName: active.status == .onBreak ? "cup.and.saucer.fill" : (active.status == .paused ? "pause.circle.fill" : "shield.lefthalf.filled"))
                        .foregroundStyle(active.status == .onBreak ? ScrollBreakTheme.cooldownAmber : ScrollBreakTheme.activeGreen)
                        .symbolEffect(.pulse, isActive: active.status == .active)

                    Text(active.status == .onBreak ? "Break · YouTube Open" : active.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)

                    Spacer()

                    Text(ScrollBreakTheme.formatCountdown(active.status == .onBreak ? active.breakRemainingSeconds(at: store.now) : active.remainingSeconds(at: store.now)))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .contentTransition(.numericText(countsDown: true))
                }
                .padding(.horizontal, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
