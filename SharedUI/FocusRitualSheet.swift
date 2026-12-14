import ScrollBreakCore
import SwiftUI

/// Pre-session Focus Ritual: pick a study task, duration, optional objective, review blocked targets, and begin.
public struct FocusRitualSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    public let tasks: [StudyTask]
    public let defaultPreset: SessionPreset
    public let defaultStrictMode: Bool
    public let strictCommitmentMinutes: Int
    public let blockingSummary: String
    public let onConfigureBlocking: (() -> Void)?
    public let onSaveNewTask: (StudyTask) -> Void
    public let onDeleteTask: ((UUID) -> Void)?
    public let onStart: (_ preset: SessionPreset, _ taskTitle: String, _ objective: String, _ strictMode: Bool) -> Void

    @State private var selectedTaskID: UUID?
    @State private var selectedPreset: SessionPreset
    @State private var objectiveText: String = ""
    @State private var strictMode: Bool
    @State private var showNewTaskFields = false
    @State private var isManagingTasks = false
    @State private var newTaskTitle = ""

    public init(
        tasks: [StudyTask],
        defaultPreset: SessionPreset,
        defaultStrictMode: Bool,
        strictCommitmentMinutes: Int,
        blockingSummary: String,
        onConfigureBlocking: (() -> Void)? = nil,
        onSaveNewTask: @escaping (StudyTask) -> Void,
        onDeleteTask: ((UUID) -> Void)? = nil,
        onStart: @escaping (_ preset: SessionPreset, _ taskTitle: String, _ objective: String, _ strictMode: Bool) -> Void
    ) {
        self.tasks = tasks
        self.defaultPreset = defaultPreset
        self.defaultStrictMode = defaultStrictMode
        self.strictCommitmentMinutes = strictCommitmentMinutes
        self.blockingSummary = blockingSummary
        self.onConfigureBlocking = onConfigureBlocking
        self.onSaveNewTask = onSaveNewTask
        self.onDeleteTask = onDeleteTask
        self.onStart = onStart
        _selectedTaskID = State(initialValue: tasks.first?.id)
        _selectedPreset = State(initialValue: tasks.first?.defaultPreset ?? defaultPreset)
        _objectiveText = State(initialValue: tasks.first?.defaultObjective ?? "")
        _strictMode = State(initialValue: defaultStrictMode)
    }

    private var selectedTask: StudyTask? {
        tasks.first(where: { $0.id == selectedTaskID })
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 1. Study Task Selection
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("1. Study Task", systemImage: "book.closed")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            if onDeleteTask != nil && !tasks.isEmpty {
                                Button(isManagingTasks ? "Done" : "Manage") {
                                    withAnimation(.smooth) {
                                        isManagingTasks.toggle()
                                    }
                                }
                                .font(.caption.weight(.medium))
                                .liquidGlassSecondaryButton()
                            }
                            Button(showNewTaskFields ? "Done" : "New Task") {
                                withAnimation(.smooth) {
                                    showNewTaskFields.toggle()
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .liquidGlassSecondaryButton()
                        }

                        if showNewTaskFields {
                            HStack(spacing: 8) {
                                TextField("e.g., Organic Chemistry", text: $newTaskTitle)
                                    .textFieldStyle(.roundedBorder)
                                Button("Save") {
                                    let trimmed = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !trimmed.isEmpty else { return }
                                    let created = StudyTask(
                                        title: trimmed,
                                        defaultPreset: selectedPreset,
                                        defaultObjective: objectiveText,
                                        isRecurring: true
                                    )
                                    onSaveNewTask(created)
                                    selectedTaskID = created.id
                                    newTaskTitle = ""
                                    showNewTaskFields = false
                                }
                                .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(tasks) { task in
                                    let isSelected = (task.id == selectedTaskID)
                                    HStack(spacing: 4) {
                                        Button {
                                            withAnimation(.smooth) {
                                                selectedTaskID = task.id
                                                selectedPreset = task.defaultPreset
                                                if objectiveText.isEmpty || tasks.contains(where: { $0.defaultObjective == objectiveText }) {
                                                    objectiveText = task.defaultObjective
                                                }
                                            }
                                        } label: {
                                            Text(task.title)
                                                .font(.subheadline.weight(.medium))
                                                .lineLimit(1)
                                                .truncationMode(.tail)
                                                .frame(maxWidth: 230, alignment: .leading)
                                        }
                                        .buttonStyle(.plain)

                                        if isManagingTasks, let onDeleteTask {
                                            Button {
                                                withAnimation(.smooth) {
                                                    onDeleteTask(task.id)
                                                    if selectedTaskID == task.id {
                                                        selectedTaskID = tasks.first(where: { $0.id != task.id })?.id
                                                    }
                                                }
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            .buttonStyle(.plain)
                                            .accessibilityLabel("Delete \(task.title)")
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? ScrollBreakTheme.accent.opacity(0.24) : ScrollBreakTheme.elevatedSurface(for: colorScheme))
                                    )
                                    .overlay(
                                        Capsule()
                                            .stroke(isSelected ? ScrollBreakTheme.accent : Color.clear, lineWidth: 1.2)
                                    )
                                    .contextMenu {
                                        if let onDeleteTask {
                                            Button(role: .destructive) {
                                                withAnimation(.smooth) {
                                                    onDeleteTask(task.id)
                                                    if selectedTaskID == task.id {
                                                        selectedTaskID = tasks.first(where: { $0.id != task.id })?.id
                                                    }
                                                }
                                            } label: {
                                                Label("Delete Task", systemImage: "trash")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .scrollBreakCard(padding: 16)

                    // 2. Duration
                    VStack(alignment: .leading, spacing: 10) {
                        Label("2. Session Duration", systemImage: "timer")
                            .font(.subheadline.weight(.semibold))
                        SessionPresetPicker(selection: $selectedPreset)
                    }
                    .scrollBreakCard(padding: 16)

                    // 3. Optional Objective
                    VStack(alignment: .leading, spacing: 8) {
                        Label("3. Session Objective (Optional)", systemImage: "scope")
                            .font(.subheadline.weight(.semibold))
                        TextField("What will make this block feel complete?", text: $objectiveText)
                            .textFieldStyle(.roundedBorder)
                    }
                    .scrollBreakCard(padding: 16)

                    // 4. Blocking & Commitment
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("4. Distractions Blocked", systemImage: "checkmark.shield")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            if let onConfigureBlocking {
                                Button("Edit") {
                                    dismiss()
                                    onConfigureBlocking()
                                }
                                .font(.caption.weight(.semibold))
                                .liquidGlassSecondaryButton()
                            }
                        }

                        Text(blockingSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Toggle(isOn: $strictMode) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Strict Mode")
                                    .font(.subheadline.weight(.medium))
                                Text("Locks early exit for \(min(selectedPreset.minutes, strictCommitmentMinutes)) min")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tint(ScrollBreakTheme.accent)
                    }
                    .scrollBreakCard(padding: 16)

                    Button {
                        var chosenTitle = selectedTask?.title ?? "Study Focus"
                        let typedNew = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        if showNewTaskFields && !typedNew.isEmpty {
                            let created = StudyTask(
                                title: typedNew,
                                defaultPreset: selectedPreset,
                                defaultObjective: objectiveText,
                                isRecurring: true
                            )
                            onSaveNewTask(created)
                            chosenTitle = created.title
                        }
                        onStart(
                            selectedPreset,
                            chosenTitle,
                            objectiveText,
                            strictMode
                        )
                        dismiss()
                    } label: {
                        Label("BEGIN FOCUS SESSION", systemImage: "play.fill")
                            .font(.headline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)
                }
                .padding(20)
            }
            .background {
                ScrollBreakBackdropView(isBlockingActive: false)
            }
            .navigationTitle("Focus Ritual")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 560)
        #endif
    }
}
