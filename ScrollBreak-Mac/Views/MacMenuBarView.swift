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
                    Text(active.taskTitle ?? active.title)
                        .font(.subheadline.weight(.semibold))
                    if let objective = active.objective, !objective.isEmpty {
                        Text(objective)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Text(ScrollBreakTheme.formatCountdown(active.remainingSeconds(at: store.now)))
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                }

                HStack(spacing: 8) {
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

                    Button("Open App") {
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
