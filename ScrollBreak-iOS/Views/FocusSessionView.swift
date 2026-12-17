import FamilyControls
import ManagedSettings
import ScrollBreakCore
import SwiftUI

struct FocusSessionView: View {
    @Bindable var store: ScrollBreakStore
    let openBlockingTab: () -> Void

    @State private var showEndSessionSheet = false
    @State private var showInterventionSheet = false
    @State private var confirmCancelChecked = false
    @State private var selectedPreset: SessionPreset = .medium
    @State private var strictMode: Bool = false

    private let encouragingMessages = [
        "Protect this block. Your attention compounds.",
        "The urge to check passes in a few minutes.",
        "One uninterrupted session beats ten fragmented checks.",
        "Stay with the hard part of the work."
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let session = store.activeSession, session.isEnforcingBlock {
                        activeSessionContent(session)
                    } else {
                        idleSessionContent
                    }

                    if let error = store.lastActionError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(ScrollBreakTheme.dangerCoral)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .scrollBreakCard(padding: 12)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .background {
                ScrollBreakBackdropView(isBlockingActive: store.isBlockingActive)
            }
            .navigationTitle("Focus Session")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showEndSessionSheet) {
                endSessionAntiImpulseSheet
            }
            .sheet(isPresented: $showInterventionSheet) {
                if let session = store.activeSession {
                    ScrollInterventionSheet(
                        session: session,
                        scrollPassMinutes: 5,
                        strictLockRemaining: session.strictUnlockDate.map { max(0, $0.timeIntervalSince(store.now)) },
                        onReturnToStudy: {
                            store.recordIntervention(returnedToStudy: true)
                        },
                        onProceedToEndFlow: {
                            store.recordIntervention(returnedToStudy: false)
                            confirmCancelChecked = false
                            showEndSessionSheet = true
                        },
                        onUnlockScrollPass: {
                            store.grantScrollPass(minutes: 5)
                        }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func activeSessionContent(_ session: FocusSession) -> some View {
        let remaining = session.remainingSeconds(at: store.now)
        let progress = session.progress(at: store.now)
        let totalMinutes = Int(session.plannedDurationSeconds / 60)

        VStack(spacing: 20) {
            HStack {
                Label("\(totalMinutes) min block", systemImage: "hourglass")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if session.antiImpulse.strictModeEnabled {
                    Label("Strict Mode", systemImage: "lock.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ScrollBreakTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .liquidGlassCapsule(tint: ScrollBreakTheme.accent)
                }
            }

            if store.isScrollPassActive {
                HStack(spacing: 10) {
                    Image(systemName: "character.book.closed")
                        .foregroundStyle(ScrollBreakTheme.cooldownAmber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scroll Pass Active · \(ScrollBreakTheme.formatCountdown(store.scrollPassRemainingSeconds))")
                            .font(.subheadline.weight(.semibold))
                        Text("Apps are temporarily unlocked until this timer ends.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Block Now") {
                        store.endScrollPassEarly()
                    }
                    .font(.caption.weight(.semibold))
                    .liquidGlassSecondaryButton(tint: ScrollBreakTheme.activeGreen)
                }
                .scrollBreakCard(padding: 12)
            }

            if session.status == .onBreak {
                let breakRem = session.breakRemainingSeconds(at: store.now)
                FocusRingView(
                    progress: min(1.0, max(0.05, breakRem / (15 * 60))),
                    primaryText: ScrollBreakTheme.formatCountdown(breakRem),
                    secondaryText: "Eating / Resting Break · YouTube Open",
                    isBlockingActive: true,
                    accentColor: ScrollBreakTheme.cooldownAmber,
                    size: 252
                )

                Text("Study timer paused at \(ScrollBreakTheme.formatCountdown(remaining)). Instagram & TikTok stay blocked.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Button {
                    withAnimation(.smooth) {
                        store.endBreak()
                    }
                } label: {
                    Label("Resume Focus & Block YouTube", systemImage: "play.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.activeGreen)
            } else {
                FocusRingView(
                    progress: progress,
                    primaryText: ScrollBreakTheme.formatCountdown(remaining),
                    secondaryText: session.status == .paused ? "Paused · Apps Still Shielded" : (session.taskTitle ?? session.title),
                    isBlockingActive: true,
                    accentColor: session.status == .cooldownPending ? ScrollBreakTheme.cooldownAmber : ScrollBreakTheme.activeGreen,
                    size: 252
                )
            }

            if let objective = session.objective, !objective.isEmpty {
                Label(objective, systemImage: "scope")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(ScrollBreakTheme.activeGreen)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .liquidGlassCapsule(tint: ScrollBreakTheme.activeGreen)
            }

            Text(encouragingMessage(for: session))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)

            Button {
                showInterventionSheet = true
            } label: {
                Label("I want to scroll", systemImage: "lungs")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .liquidGlassSecondaryButton(tint: ScrollBreakTheme.cooldownAmber)

            HStack(spacing: 10) {
                if session.status != .onBreak {
                    Menu {
                        Button("10 min · Rest") { store.startBreak(minutes: 10, reason: "Rest Break") }
                        Button("15 min · Quick Meal") { store.startBreak(minutes: 15, reason: "Eating Break") }
                        Button("20 min · Eating") { store.startBreak(minutes: 20, reason: "Eating Break") }
                        Button("30 min · Long Break") { store.startBreak(minutes: 30, reason: "Meal & Rest") }
                    } label: {
                        Label("Break", systemImage: "cup.and.saucer.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                    }
                    .liquidGlassSecondaryButton(tint: ScrollBreakTheme.cooldownAmber)
                }

                Button {
                    withAnimation(.smooth) {
                        if store.isScrollPassActive {
                HStack(spacing: 10) {
                    Image(systemName: "character.book.closed")
                        .foregroundStyle(ScrollBreakTheme.cooldownAmber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scroll Pass Active · \(ScrollBreakTheme.formatCountdown(store.scrollPassRemainingSeconds))")
                            .font(.subheadline.weight(.semibold))
                        Text("Apps are temporarily unlocked until this timer ends.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Block Now") {
                        store.endScrollPassEarly()
                    }
                    .font(.caption.weight(.semibold))
                    .liquidGlassSecondaryButton(tint: ScrollBreakTheme.activeGreen)
                }
                .scrollBreakCard(padding: 12)
            }

            if session.status == .onBreak {
                            store.endBreak()
                        } else if session.status == .paused {
                            store.resumeSession()
                        } else {
                            store.pauseSession()
                        }
                    }
                } label: {
                    Label(
                        session.status == .onBreak ? "Resume" : (session.status == .paused ? "Resume" : "Pause"),
                        systemImage: (session.status == .paused || session.status == .onBreak) ? "play.fill" : "pause.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                }
                .liquidGlassSecondaryButton()

                Button {
                    confirmCancelChecked = false
                    showEndSessionSheet = true
                } label: {
                    Label("End", systemImage: "xmark.circle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                }
                .liquidGlassSecondaryButton(tint: ScrollBreakTheme.dangerCoral)
            }
        }
        .scrollBreakCard(padding: 20, cornerRadius: 24)

        blockedAppsCard
    }

    private var idleSessionContent: some View {
        VStack(spacing: 20) {
            FocusRingView(
                progress: 1.0,
                primaryText: "\(selectedPreset.minutes):00",
                secondaryText: "Choose a focus duration",
                isBlockingActive: store.isBlockingActive,
                accentColor: ScrollBreakTheme.accent,
                size: 222
            )

            SessionPresetPicker(selection: $selectedPreset)

            Toggle(isOn: $strictMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Strict Mode")
                        .font(.subheadline.weight(.medium))
                    Text("Prevents early cancellation during the commitment window.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(ScrollBreakTheme.accent)

            Button {
                withAnimation(.smooth) {
                    store.startFocusSession(preset: selectedPreset, strictMode: strictMode)
                }
            } label: {
                Label("START FOCUS", systemImage: "play.fill")
                    .font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
            }
            .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)
        }
        .scrollBreakCard(padding: 20, cornerRadius: 24)
    }

    private var blockedAppsCard: some View {
        let selection = store.screenTime.selection
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Shielded During This Session")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Edit") {
                    openBlockingTab()
                }
                .font(.caption.weight(.semibold))
                .liquidGlassSecondaryButton()
            }

            if ScreenTimeManager.isFreePersonalSigningBuild {
                Text("Personal Team Shortcuts: Instagram & TikTok block during Focus & Break; YouTube blocks during Focus and automatically unlocks on Break.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if !store.screenTime.isAuthorized {
                Text("Screen Time permission is not authorized yet, so iOS cannot enforce app shields.")
                    .font(.caption)
                    .foregroundStyle(ScrollBreakTheme.cooldownAmber)
            } else if !store.screenTime.hasSelectedTargets {
                Text("No apps selected yet. Tap Edit to pick Instagram, TikTok, or other apps.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(selection.applicationTokens), id: \.self) { token in
                        Label(token)
                            .font(.subheadline)
                    }
                    ForEach(Array(selection.categoryTokens), id: \.self) { token in
                        Label(token)
                            .font(.subheadline)
                    }
                    ForEach(Array(selection.webDomainTokens), id: \.self) { token in
                        Label(token)
                            .font(.subheadline)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 16)
    }

    private var endSessionAntiImpulseSheet: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 42))
                    .foregroundStyle(ScrollBreakTheme.cooldownAmber)

                switch store.earlyEndEvaluation {
                case .lockedByStrictMode(_, let remaining):
                    Text("Strict Mode Commitment Active")
                        .font(.title3.weight(.semibold))
                    Text("Early exit is locked for another \(ScrollBreakTheme.formatCountdown(remaining)). Stay with your commitment.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                case .requiresCooldownStart(let seconds):
                    let mins = Int(seconds / 60)
                    Text("Anti-Impulse Cooldown")
                        .font(.title3.weight(.semibold))
                    Text("To avoid impulsive cancellations, ScrollBreak requires a \(mins)-minute cooldown while blocking remains active.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Button {
                        store.requestEarlyEndCooldown()
                    } label: {
                        Text("Start \(mins)-Minute Cooldown")
                            .font(.headline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .liquidGlassProminentButton(tint: ScrollBreakTheme.cooldownAmber)

                case .cooldownInProgress(_, let remaining):
                    Text("Cooldown in Progress")
                        .font(.title3.weight(.semibold))
                    Text(ScrollBreakTheme.formatCountdown(remaining))
                        .font(.system(size: 44, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                    Text("Apps remain shielded until the cooldown finishes. You can return to focus anytime.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Button {
                        store.cancelPendingCooldown()
                        showEndSessionSheet = false
                    } label: {
                        Text("Keep Focusing")
                            .font(.headline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .liquidGlassProminentButton(tint: ScrollBreakTheme.activeGreen)

                case .readyForConfirmedCancellation:
                    Text("Confirm Ending Focus")
                        .font(.title3.weight(.semibold))
                    Text("Are you sure you want to remove app shields before your planned study timer completes?")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Toggle("I intentionally want to stop studying early", isOn: $confirmCancelChecked)
                        .font(.subheadline)

                    Button {
                        store.confirmEarlyEnd()
                        showEndSessionSheet = false
                    } label: {
                        Text("End Session & Unblock")
                            .font(.headline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .liquidGlassProminentButton(tint: ScrollBreakTheme.dangerCoral)
                    .disabled(!confirmCancelChecked)

                case nil:
                    Text("No active session.")
                }

                Spacer()
            }
            .padding(24)
            .navigationTitle("End Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        showEndSessionSheet = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func encouragingMessage(for session: FocusSession) -> String {
        let elapsedMin = Int(session.elapsedFocusedSeconds(at: store.now) / 60)
        let index = (elapsedMin / 5) % encouragingMessages.count
        return encouragingMessages[index]
    }
}
