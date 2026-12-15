import ScrollBreakCore
import SwiftUI

/// Displays daily missions with live progress and customizable objective targets.
public struct DailyMissionsCard: View {
    @Environment(\.colorScheme) private var colorScheme
    public let missions: [DailyMissionProgress]
    public let onToggleCustomMission: (UUID) -> Void
    public let onAddMission: (String, DailyMissionKind, Int) -> Void
    public let onDeleteMission: ((UUID) -> Void)?
    public let onClearCustomMissions: (() -> Void)?
    public let onStartMissionFocus: ((DailyMission) -> Void)?
    public let onImportTasks: (() -> Void)?

    @State private var showAddSheet = false
    @State private var newTitle = ""
    @State private var newKind: DailyMissionKind = .focusMinutes
    @State private var newTarget = 60

    public init(
        missions: [DailyMissionProgress],
        onToggleCustomMission: @escaping (UUID) -> Void,
        onAddMission: @escaping (String, DailyMissionKind, Int) -> Void,
        onDeleteMission: ((UUID) -> Void)? = nil,
        onClearCustomMissions: (() -> Void)? = nil,
        onStartMissionFocus: ((DailyMission) -> Void)? = nil,
        onImportTasks: (() -> Void)? = nil
    ) {
        self.missions = missions
        self.onToggleCustomMission = onToggleCustomMission
        self.onAddMission = onAddMission
        self.onDeleteMission = onDeleteMission
        self.onClearCustomMissions = onClearCustomMissions
        self.onStartMissionFocus = onStartMissionFocus
        self.onImportTasks = onImportTasks
    }

    private var completedCount: Int {
        missions.filter(\.isCompleted).count
    }

    private var hasCustomMissions: Bool {
        missions.contains { $0.mission.kind == .customObjective }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily Missions")
                        .font(.headline)
                    Text("\(completedCount) of \(missions.count) completed today")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if hasCustomMissions, let onClearCustomMissions {
                    Button {
                        withAnimation(.smooth) {
                            onClearCustomMissions()
                        }
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption.weight(.medium))
                    }
                    .liquidGlassSecondaryButton()
                    .accessibilityLabel("Clear imported tasks")
                }
                if let onImportTasks {
                    Button {
                        onImportTasks()
                    } label: {
                        Label("Import", systemImage: "doc.badge.plus")
                            .font(.caption.weight(.semibold))
                    }
                    .liquidGlassSecondaryButton()
                }
                Button {
                    newTitle = ""
                    showAddSheet = true
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                }
                .liquidGlassSecondaryButton()
            }

            if missions.isEmpty {
                Text("Add a realistic daily study mission to keep your routine grounded.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 10) {
                    ForEach(missions) { item in
                        missionRow(item)
                    }
                }
            }
        }
        .scrollBreakCard(padding: 18)
        .sheet(isPresented: $showAddSheet) {
            addMissionSheet
        }
    }

    private func missionRow(_ item: DailyMissionProgress) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if item.mission.kind == .customObjective {
                    Button {
                        withAnimation(.smooth) {
                            onToggleCustomMission(item.mission.id)
                        }
                    } label: {
                        Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(item.isCompleted ? ScrollBreakTheme.activeGreen : .secondary)
                    }
                    .buttonStyle(.plain)
                } else {
                    Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "target")
                        .foregroundStyle(item.isCompleted ? ScrollBreakTheme.activeGreen : ScrollBreakTheme.accent)
                }

                Text(item.mission.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .strikethrough(item.isCompleted, color: .secondary)
                    .foregroundStyle(item.isCompleted ? .secondary : .primary)

                Spacer(minLength: 8)

                Text(progressLabel(item))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(item.isCompleted ? ScrollBreakTheme.activeGreen : .secondary)

                if item.mission.kind == .customObjective && !item.isCompleted, let onStartMissionFocus {
                    Button {
                        withAnimation(.smooth) {
                            onStartMissionFocus(item.mission)
                        }
                    } label: {
                        Image(systemName: "play.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(ScrollBreakTheme.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Start focus for \(item.mission.title)")
                }

                if item.mission.kind == .customObjective, let onDeleteMission {
                    Button {
                        withAnimation(.smooth) {
                            onDeleteMission(item.mission.id)
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete \(item.mission.title)")
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(ScrollBreakTheme.elevatedSurface(for: colorScheme))
                    Capsule()
                        .fill(item.isCompleted ? ScrollBreakTheme.activeGreen : ScrollBreakTheme.accent)
                        .frame(width: max(4, geo.size.width * item.fraction))
                        .animation(.smooth(duration: 0.35), value: item.fraction)
                }
            }
            .frame(height: 5)
        }
    }

    private func progressLabel(_ item: DailyMissionProgress) -> String {
        switch item.mission.kind {
        case .focusMinutes:
            return "\(item.currentValue)/\(item.targetValue)m"
        case .completedSessions:
            return "\(item.currentValue)/\(item.targetValue)"
        case .customObjective:
            return item.isCompleted ? "Done" : "Pending"
        }
    }

    private var addMissionSheet: some View {
        NavigationStack {
            Form {
                Section("Mission") {
                    TextField("e.g., Study 90 minutes without feeds", text: $newTitle)
                    Picker("Type", selection: $newKind) {
                        Text("Focus Minutes").tag(DailyMissionKind.focusMinutes)
                        Text("Completed Sessions").tag(DailyMissionKind.completedSessions)
                        Text("Custom Objective").tag(DailyMissionKind.customObjective)
                    }
                    if newKind == .focusMinutes {
                        Stepper("Target: \(newTarget) minutes", value: $newTarget, in: 15...300, step: 15)
                    } else if newKind == .completedSessions {
                        Stepper("Target: \(min(10, max(1, newTarget))) sessions", value: $newTarget, in: 1...10)
                    }
                }
            }
            .navigationTitle("New Daily Mission")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showAddSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let fallbackTitle: String
                        switch newKind {
                        case .focusMinutes: fallbackTitle = "Focus for \(newTarget) minutes"
                        case .completedSessions: fallbackTitle = "Complete \(min(10, max(1, newTarget))) sessions"
                        case .customObjective: fallbackTitle = "Complete study objective"
                        }
                        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        let resolvedTarget = newKind == .customObjective ? 1 : (newKind == .completedSessions ? min(10, max(1, newTarget)) : newTarget)
                        onAddMission(trimmed.isEmpty ? fallbackTitle : trimmed, newKind, resolvedTarget)
                        showAddSheet = false
                    }
                }
            }
            #if os(macOS)
            .padding(20)
            .frame(width: 420, height: 280)
            #endif
        }
    }
}
