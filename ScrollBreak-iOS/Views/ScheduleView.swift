import ScrollBreakCore
import SwiftUI

struct ScheduleView: View {
    @Bindable var store: ScrollBreakStore
    var openFocusTab: (() -> Void)? = nil
    @State private var editingSchedule: FocusSchedule?
    @State private var isCreatingNew = false

    var body: some View {
        NavigationStack {
            List {
                Section {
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
                            openFocusTab?()
                        }
                    )
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                if let error = store.screenTime.lastDeviceActivityError {
                    Section {
                        Text("DeviceActivity scheduling notice: \(error)")
                            .font(.caption)
                            .foregroundStyle(ScrollBreakTheme.cooldownAmber)
                    }
                }

                Section {
                    ForEach(store.snapshot.schedules) { schedule in
                        ScheduleRowView(
                            schedule: schedule,
                            isCurrentlyActive: store.activeSchedules.contains(where: { $0.id == schedule.id }),
                            onToggle: { enabled in
                                store.toggleSchedule(schedule.id, isEnabled: enabled)
                            },
                            onEdit: {
                                editingSchedule = schedule
                            }
                        )
                    }
                    .onDelete { offsets in
                        store.deleteSchedules(at: offsets)
                    }
                } header: {
                    Text("Recurring Study Windows")
                } footer: {
                    if ScreenTimeManager.isFreePersonalSigningBuild {
                        Text("Enabled schedules are evaluated automatically whenever your Apple Shortcuts automation checks Is ScrollBreak Blocking Active.")
                    } else {
                        Text("Enabled schedules register background monitoring with Apple's DeviceActivityCenter so shields activate automatically on selected weekdays.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background {
                ScrollBreakBackdropView(isBlockingActive: store.isBlockingActive)
            }
            .navigationTitle("Schedules")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isCreatingNew = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .onAppear {
                store.calendarService.refreshPermissionAndAnalyzeIfAuthorized()
            }
            .sheet(item: $editingSchedule) { schedule in
                ScheduleEditorSheet(schedule: schedule) { updated in
                    store.upsertSchedule(updated)
                }
            }
            .sheet(isPresented: $isCreatingNew) {
                ScheduleEditorSheet(
                    schedule: FocusSchedule(
                        name: "Study Block",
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
}

private struct ScheduleRowView: View {
    let schedule: FocusSchedule
    let isCurrentlyActive: Bool
    let onToggle: (Bool) -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(schedule.name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        if isCurrentlyActive {
                            Text("ACTIVE")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(ScrollBreakTheme.activeGreen.opacity(0.2)))
                                .foregroundStyle(ScrollBreakTheme.activeGreen)
                        }
                    }

                    Text("\(schedule.startTime.formattedString()) – \(schedule.endTime.formattedString())")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)

                    Text(schedule.weekdaySummary + (schedule.strictMode ? " · Strict Mode" : ""))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            Toggle("", isOn: Binding(
                get: { schedule.isEnabled },
                set: { onToggle($0) }
            ))
            .labelsHidden()
            .tint(ScrollBreakTheme.accent)
        }
        .padding(.vertical, 4)
    }
}

private struct ScheduleEditorSheet: View {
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
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Schedule Name", text: $name)
                    Toggle("Enabled", isOn: $isEnabled)
                    Toggle("Strict Mode", isOn: $strictMode)
                }

                Section("Days") {
                    HStack(spacing: 6) {
                        ForEach(Weekday.mondayFirstOrder) { day in
                            let selected = weekdays.contains(day)
                            Button {
                                if selected {
                                    weekdays.remove(day)
                                } else {
                                    weekdays.insert(day)
                                }
                            } label: {
                                Text(day.singleLetter)
                                    .font(.caption.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        Circle()
                                            .fill(selected ? ScrollBreakTheme.accent : Color.secondary.opacity(0.18))
                                    )
                                    .foregroundStyle(selected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Study Window") {
                    DatePicker("Start Time", selection: $startDate, displayedComponents: .hourAndMinute)
                    DatePicker("End Time", selection: $endDate, displayedComponents: .hourAndMinute)
                }
            }
            .navigationTitle("Edit Schedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let startComps = Calendar.current.dateComponents([.hour, .minute], from: startDate)
                        let endComps = Calendar.current.dateComponents([.hour, .minute], from: endDate)
                        let updated = FocusSchedule(
                            id: originalID,
                            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Study Block" : name,
                            weekdays: weekdays,
                            startTime: ScheduleTime(hour: startComps.hour ?? 9, minute: startComps.minute ?? 0),
                            endTime: ScheduleTime(hour: endComps.hour ?? 12, minute: endComps.minute ?? 0),
                            isEnabled: isEnabled,
                            strictMode: strictMode
                        )
                        onSave(updated)
                        dismiss()
                    }
                    .disabled(weekdays.isEmpty)
                }
            }
        }
    }
}
