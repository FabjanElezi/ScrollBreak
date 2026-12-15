import ScrollBreakCore
import SwiftUI

enum MacNavItem: String, CaseIterable, Identifiable {
    case dashboard = "Dashboard"
    case focus = "Focus Session"
    case websites = "Website Blocking"
    case schedules = "Schedules"
    case statistics = "Statistics"
    case settings = "Settings"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .dashboard: return "circle.dashed.inset.filled"
        case .focus: return "timer"
        case .websites: return "globe.badge.chevron.backward"
        case .schedules: return "calendar.badge.clock"
        case .statistics: return "chart.bar.xaxis"
        case .settings: return "slider.horizontal.3"
        }
    }
}

struct MacRootView: View {
    @Bindable var store: MacScrollBreakStore
    @State private var selection: MacNavItem? = .dashboard

    var body: some View {
        NavigationSplitView {
            List(MacNavItem.allCases, selection: $selection) { item in
                Label(item.rawValue, systemImage: item.systemImage)
                    .tag(item)
            }
            .navigationSplitViewColumnWidth(min: 195, ideal: 220, max: 255)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    BlockingStatusPill(
                        isBlocking: store.isBlockingActive,
                        label: store.isBlockingActive ? "Blocking Active" : "Standby"
                    )
                    Text(store.syncState.summaryText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } detail: {
            ZStack {
                ScrollBreakBackdropView(isBlockingActive: store.isBlockingActive)

                Group {
                    switch selection ?? .dashboard {
                    case .dashboard:
                        MacDashboardView(
                            store: store,
                            openFocus: { selection = .focus },
                            openWebsites: { selection = .websites }
                        )
                    case .focus:
                        MacFocusSessionView(store: store)
                    case .websites:
                        MacWebsiteBlockingView(store: store)
                    case .schedules:
                        MacScheduleView(store: store, openFocus: { selection = .focus })
                    case .statistics:
                        MacStatisticsView(store: store)
                    case .settings:
                        MacSettingsView(store: store)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    if let active = store.activeSession, active.isEnforcingBlock {
                        Button {
                            selection = .focus
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "timer")
                                Text(ScrollBreakTheme.formatCountdown(active.remainingSeconds(at: store.now)))
                                    .monospacedDigit()
                                    .contentTransition(.numericText(countsDown: true))
                            }
                        }
                    }
                }
            }
        }
    }
}
