import ScrollBreakCore
import SwiftUI

struct MacScheduleView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var store: MacScrollBreakStore
    var openFocus: (() -> Void)? = nil
    @State private var editingSchedule: FocusSchedule?
    @State private var showNewSheet = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Study Schedules")
                            .font(.title2.weight(.semibold))
                        Text("Browser extensions automatically enforce blocking during enabled schedule windows.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        showNewSheet = true
                    } label: {
                        Label("New Schedule", systemImage: "plus")
                    }
                    .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)
                }

                CalendarAdvisorCard(
                    calendarService: store.calendarService,
                    existingSchedules: store.snapshot.schedules,
                    hasActiveSession: store.activeSession != nil,
                    onScheduleSuggestion: { created in
                        store.upsertSchedule(created)
                    },
                    onStartSuggestedSession: { preset, title in
                        store.startFocusSession(
                            preset: preset,
                            strictMode: store.snapshot.preferences.strictModeDefault,
                            title: title
                        )
                        openFocus?()
                    }
                )

                ForEach(store.snapshot.schedules) { schedule in
                    let isActive = store.activeSchedules.contains(where: { $0.id == schedule.id })
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(schedule.name)
                                    .font(.headline)
                                if isActive {
                                    Text("ACTIVE")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(ScrollBreakTheme.activeGreen.opacity(0.2)))
                                        .foregroundStyle(ScrollBreakTheme.activeGreen)
                                }
                            }
                            Text("\(schedule.startTime.formattedString()) – \(schedule.endTime.formattedString()) · \(schedule.weekdaySummary)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button("Edit") {
                            editingSchedule = schedule
                        }
                        .liquidGlassSecondaryButton()

                        Button(role: .destructive) {
                            store.deleteSchedule(schedule.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(ScrollBreakTheme.dangerCoral)

                        Toggle("", isOn: Binding(
                            get: { schedule.isEnabled },
                            set: { store.toggleSchedule(schedule.id, isEnabled: $0) }
                        ))
                        .labelsHidden()
                        .tint(ScrollBreakTheme.accent)
                    }
                    .scrollBreakCard(padding: 16)
                }
            }
            .padding(28)
        }
        .onAppear {
            store.calendarService.refreshPermissionAndAnalyzeIfAuthorized()
        }
        .sheet(item: $editingSchedule) { schedule in
            MacScheduleEditorSheet(schedule: schedule) { updated in
                store.upsertSchedule(updated)
            }
        }
        .sheet(isPresented: $showNewSheet) {
            MacScheduleEditorSheet(
                schedule: FocusSchedule(
                    name: "Deep Study Block",
                    weekdays: [.monday, .tuesday, .wednesday, .thursday, .friday],
                    startTime: ScheduleTime(hour: 14, minute: 0),
                    endTime: ScheduleTime(hour: 17, minute: 0),
                    isEnabled: true
                )
            ) { created in
                store.upsertSchedule(created)
            }
        }
    }
}

private struct MacScheduleEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var weekdays: Set<Weekday>
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var isEnabled: Bool
    @State private var strictMode: Bool
    private let originalID: UUID
    private let onSave: (FocusSchedule) -> Void

    init(schedule: FocusSchedule, onSave: @escaping (FocusSchedule) -> Void) {
        self.originalID = schedule.id
        self.onSave = onSave
        _name = State(initialValue: schedule.name)
        _weekdays = State(initialValue: schedule.weekdays)
        _startDate = State(initialValue: Calendar.current.date(from: schedule.startTime.dateComponents()) ?? Date())
        _endDate = State(initialValue: Calendar.current.date(from: schedule.endTime.dateComponents()) ?? Date())
        _isEnabled = State(initialValue: schedule.isEnabled)
        _strictMode = State(initialValue: schedule.strictMode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Edit Study Schedule")
                .font(.title3.weight(.semibold))

            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)

            HStack(spacing: 6) {
                ForEach(Weekday.mondayFirstOrder) { day in
                    let selected = weekdays.contains(day)
                    Button {
                        if selected { weekdays.remove(day) } else { weekdays.insert(day) }
                    } label: {
                        Text(day.shortName)
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 8).fill(selected ? ScrollBreakTheme.accent : Color.secondary.opacity(0.18)))
                            .foregroundStyle(selected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack {
                DatePicker("Start", selection: $startDate, displayedComponents: .hourAndMinute)
                Spacer()
                DatePicker("End", selection: $endDate, displayedComponents: .hourAndMinute)
            }

            Toggle("Enabled", isOn: $isEnabled)
            Toggle("Strict Mode", isOn: $strictMode)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    let sComps = Calendar.current.dateComponents([.hour, .minute], from: startDate)
                    let eComps = Calendar.current.dateComponents([.hour, .minute], from: endDate)
                    let updated = FocusSchedule(
                        id: originalID,
                        name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Study Block" : name,
                        weekdays: weekdays,
                        startTime: ScheduleTime(hour: sComps.hour ?? 9, minute: sComps.minute ?? 0),
                        endTime: ScheduleTime(hour: eComps.hour ?? 12, minute: eComps.minute ?? 0),
                        isEnabled: isEnabled,
                        strictMode: strictMode
                    )
                    onSave(updated)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(weekdays.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 440)
    }
}
