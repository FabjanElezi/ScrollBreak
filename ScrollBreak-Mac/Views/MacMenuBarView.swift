import AppKit
import ScrollBreakCore
import SwiftUI

/// Native macOS Menu Bar popover companion for instant focus control and status.
struct MacMenuBarView: View {
    @Environment(\.openWindow) private var openWindow
    @Bindable var store: MacScrollBreakStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("ScrollBreak", systemImage: store.isBlockingActive ? "shield.lefthalf.filled" : "circle.dashed.inset.filled")
                    .font(.headline)
                    .foregroundStyle(store.isBlockingActive ? ScrollBreakTheme.activeGreen : .primary)
                Spacer()
                Text(store.isBlockingActive ? "Protected" : "Standby")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(store.isBlockingActive ? ScrollBreakTheme.activeGreen : .secondary)
            }

            Divider()

            if let active = store.activeSession, active.isEnforcingBlock {
                VStack(alignment: .leading, spacing: 6) {
                    Text(active.status == .onBreak ? "Eating / Resting Break · YouTube Open" : (active.taskTitle ?? active.title))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(active.status == .onBreak ? ScrollBreakTheme.cooldownAmber : .primary)
                    if let objective = active.objective, !objective.isEmpty {
                        Text(objective)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Text(ScrollBreakTheme.formatCountdown(active.status == .onBreak ? active.breakRemainingSeconds(at: store.now) : active.remainingSeconds(at: store.now)))
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                }

                HStack(spacing: 8) {
                    if active.status == .onBreak {
                        Button {
                            store.endBreak()
                        } label: {
                            Label("Resume", systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .liquidGlassProminentButton(tint: ScrollBreakTheme.activeGreen)
                    } else {
                        Button {
                            store.startBreak(minutes: 15, reason: "Eating Break")
                        } label: {
                            Label("Break", systemImage: "cup.and.saucer.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .liquidGlassSecondaryButton(tint: ScrollBreakTheme.cooldownAmber)

                        Button {
                            if active.status == .paused {
                                store.resumeSession()
                            } else {
                                store.pauseSession()
                            }
                        } label: {
                            Label(
                                active.status == .paused ? "Resume" : "Pause",
                                systemImage: active.status == .paused ? "play.fill" : "pause.fill"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .liquidGlassSecondaryButton()
                    }

                    Button("Open") {
                        activateMainWindow()
                    }
                    .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)
                }
            } else {
                let stats = store.statisticsSummary
                Text("Today: \(stats.todayFocusedMinutes)m focused · \(stats.todayBlockedAttempts) blocked")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    ForEach(SessionPreset.allCases) { preset in
                        Button(preset.title) {
                            store.startFocusSession(
                                preset: preset,
                                strictMode: store.snapshot.preferences.strictModeDefault
                            )
                        }
                        .frame(maxWidth: .infinity)
                        .liquidGlassSecondaryButton()
                    }
                }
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

            Divider()

            HStack {
                Button("Open ScrollBreak & Settings") {
                    activateMainWindow()
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.medium))

                Spacer()

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 290)
    }

    private func activateMainWindow() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        openWindow(id: "main")
    }
}
