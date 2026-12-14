import ScrollBreakCore
import SwiftUI

struct MacFocusSessionView: View {
    @Bindable var store: MacScrollBreakStore
    @State private var showEndSheet = false
    @State private var showInterventionSheet = false
    @State private var confirmChecked = false
    @State private var selectedPreset: SessionPreset = .medium
    @State private var strictMode = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                if let session = store.activeSession, session.isEnforcingBlock {
                    activeView(session)
                } else {
                    idleView
                }
            }
            .padding(28)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showEndSheet) {
            antiImpulseSheet
        }
        .sheet(isPresented: $showInterventionSheet) {
            if let session = store.activeSession {
                ScrollInterventionSheet(
                    session: session,
                    onReturnToStudy: {
                        store.recordIntervention(returnedToStudy: true)
                    },
                    onProceedToEndFlow: {
                        store.recordIntervention(returnedToStudy: false)
                        confirmChecked = false
                        showEndSheet = true
                    }
                )
            }
        }
    }

    @ViewBuilder
    private func activeView(_ session: FocusSession) -> some View {
        VStack(spacing: 20) {
            HStack {
                Label("\(Int(session.plannedDurationSeconds / 60)) min focus", systemImage: "hourglass")
                    .font(.subheadline.weight(.medium))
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

            FocusRingView(
                progress: session.progress(at: store.now),
                primaryText: ScrollBreakTheme.formatCountdown(session.remainingSeconds(at: store.now)),
                secondaryText: session.status == .paused ? "Paused · Sites Still Blocked" : (session.taskTitle ?? session.title),
                isBlockingActive: true,
                accentColor: session.status == .cooldownPending ? ScrollBreakTheme.cooldownAmber : ScrollBreakTheme.activeGreen,
                size: 252
            )

            if let objective = session.objective, !objective.isEmpty {
                Label(objective, systemImage: "scope")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(ScrollBreakTheme.activeGreen)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .liquidGlassCapsule(tint: ScrollBreakTheme.activeGreen)
            }

            Button {
                showInterventionSheet = true
            } label: {
                Label("I want to scroll", systemImage: "lungs")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
            }
            .liquidGlassSecondaryButton(tint: ScrollBreakTheme.cooldownAmber)

            HStack(spacing: 12) {
                Button {
                    withAnimation(.smooth) {
                        if session.status == .paused {
                            store.resumeSession()
                        } else {
                            store.pauseSession()
                        }
                    }
                } label: {
                    Label(
                        session.status == .paused ? "Resume" : "Pause",
                        systemImage: session.status == .paused ? "play.fill" : "pause.fill"
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .liquidGlassSecondaryButton()

                Button {
                    confirmChecked = false
                    showEndSheet = true
                } label: {
                    Label("End Early", systemImage: "xmark.circle")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .liquidGlassSecondaryButton(tint: ScrollBreakTheme.dangerCoral)
            }
        }
        .scrollBreakCard(padding: 24, cornerRadius: 24)

        VStack(alignment: .leading, spacing: 10) {
            Text("Blocked Websites During This Session")
                .font(.headline)
            let enabledDomains = store.snapshot.blockedDomains.filter(\.isEnabled)
            ForEach(enabledDomains) { rule in
                HStack {
                    Image(systemName: "hand.raised.shield.fill")
                        .foregroundStyle(ScrollBreakTheme.activeGreen)
                    Text(rule.domain)
                        .font(.subheadline.monospaced())
                    Spacer()
                    Text(rule.includeSubdomains ? "+ subdomains" : "exact host")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 20)
    }

    private var idleView: some View {
        VStack(spacing: 20) {
            FocusRingView(
                progress: 1.0,
                primaryText: "\(selectedPreset.minutes):00",
                secondaryText: "Ready to start",
                isBlockingActive: store.isBlockingActive,
                accentColor: ScrollBreakTheme.accent,
                size: 230
            )

            SessionPresetPicker(selection: $selectedPreset)

            Toggle("Strict Mode (lock early cancellation)", isOn: $strictMode)
                .tint(ScrollBreakTheme.accent)

            Button {
                withAnimation(.smooth) {
                    store.startFocusSession(preset: selectedPreset, strictMode: strictMode)
                }
            } label: {
                Label("START FOCUS", systemImage: "play.fill")
                    .font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            }
            .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)
        }
        .scrollBreakCard(padding: 24, cornerRadius: 24)
    }

    private var antiImpulseSheet: some View {
        VStack(spacing: 18) {
            Image(systemName: "hand.raised.shield.fill")
                .font(.system(size: 38))
                .foregroundStyle(ScrollBreakTheme.cooldownAmber)

            switch store.earlyEndEvaluation {
            case .lockedByStrictMode(_, let remaining):
                Text("Strict Mode Active")
                    .font(.title3.weight(.semibold))
                Text("Early exit is locked for another \(ScrollBreakTheme.formatCountdown(remaining)).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

            case .requiresCooldownStart(let seconds):
                let mins = Int(seconds / 60)
                Text("Anti-Impulse Cooldown")
                    .font(.title3.weight(.semibold))
                Text("Start a \(mins)-minute cooldown before ending early. Websites stay blocked during the cooldown.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Start \(mins)-Minute Cooldown") {
                    store.requestEarlyEndCooldown()
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.cooldownAmber)

            case .cooldownInProgress(_, let remaining):
                Text("Cooldown Counting Down")
                    .font(.title3.weight(.semibold))
                Text(ScrollBreakTheme.formatCountdown(remaining))
                    .font(.system(size: 38, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                Button("Keep Focusing") {
                    store.cancelPendingCooldown()
                    showEndSheet = false
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.activeGreen)

            case .readyForConfirmedCancellation:
                Text("Confirm Ending Focus")
                    .font(.title3.weight(.semibold))
                Toggle("I intentionally want to end my focus block early", isOn: $confirmChecked)
                Button("End Session & Unblock") {
                    store.confirmEarlyEnd()
                    showEndSheet = false
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.dangerCoral)
                .disabled(!confirmChecked)

            case nil:
                Text("No active session.")
            }

            Button("Close") {
                showEndSheet = false
            }
            .liquidGlassSecondaryButton()
        }
        .padding(28)
        .frame(width: 420)
    }
}
