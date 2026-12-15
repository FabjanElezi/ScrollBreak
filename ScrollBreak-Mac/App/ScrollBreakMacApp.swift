import ScrollBreakCore
import SwiftUI

@main
struct ScrollBreakMacApp: App {
    @State private var store = MacScrollBreakStore()

    var body: some Scene {
        WindowGroup(id: "main") {
            MacRootView(store: store)
                .preferredColorScheme(
                    ScrollBreakTheme.preferredColorScheme(from: store.snapshot.preferences.appearance)
                )
                .frame(minWidth: 880, minHeight: 600)
                .task {
                    await SessionNotificationManager.shared.requestAuthorizationIfNeeded()
                    await store.syncWithCloudKit()
                }
        }
        .windowStyle(.titleBar)

        MenuBarExtra {
            MacMenuBarView(store: store)
                .preferredColorScheme(
                    ScrollBreakTheme.preferredColorScheme(from: store.snapshot.preferences.appearance)
                )
        } label: {
            if let active = store.activeSession, active.isEnforcingBlock {
                HStack(spacing: 4) {
                    if active.status == .onBreak {
                        Image(systemName: "cup.and.saucer.fill")
                        Text(ScrollBreakTheme.formatCountdown(active.breakRemainingSeconds(at: store.now)))
                            .monospacedDigit()
                    } else {
                        Image(systemName: active.status == .paused ? "pause.circle.fill" : "shield.lefthalf.filled")
                        Text(ScrollBreakTheme.formatCountdown(active.remainingSeconds(at: store.now)))
                            .monospacedDigit()
                    }
                }
            } else {
                Image(systemName: store.isBlockingActive ? "shield.lefthalf.filled" : "shield")
            }
        }
        .menuBarExtraStyle(.window)
    }
}
