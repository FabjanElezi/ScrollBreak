import ScrollBreakCore
import SwiftUI

@main
struct ScrollBreakApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = ScrollBreakStore()
    @State private var deepLinkTab: MainTab?
    @State private var openRitualFromDeepLink = false

    var body: some Scene {
        WindowGroup {
            RootTabView(
                store: store,
                externalSelectedTab: $deepLinkTab,
                openRitualRequested: $openRitualFromDeepLink
            )
            .preferredColorScheme(
                ScrollBreakTheme.preferredColorScheme(from: store.snapshot.preferences.appearance)
            )
            .task {
                await SessionNotificationManager.shared.requestAuthorizationIfNeeded()
                await store.syncWithCloudKit()
            }
            .onOpenURL { url in
                handleDeepLink(url)
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                store.handleSceneDidBecomeActive()
            }
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "scrollbreak" else { return }
        switch url.host {
        case "focus":
            deepLinkTab = .focus
        case "ritual":
            deepLinkTab = .dashboard
            openRitualFromDeepLink = true
        case "challenge":
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let appName = comps?.queryItems?.first(where: { $0.name == "app" })?.value ?? "Blocked App"
            store.presentScrollChallenge(appName: appName)
        case "start":
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let mins = comps?.queryItems?.first(where: { $0.name == "minutes" })?.value.flatMap(Int.init) ?? 25
            let preset = SessionPreset(rawValue: mins) ?? .short
            if store.activeSession == nil {
                store.startFocusSession(
                    preset: preset,
                    strictMode: store.snapshot.preferences.strictModeDefault
                )
            }
            deepLinkTab = .focus
        default:
            deepLinkTab = .dashboard
        }
    }
}
