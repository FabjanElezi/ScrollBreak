import Foundation

/// A saved or recurring study task chosen during the pre-session Focus Ritual.
public struct StudyTask: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var title: String
    public var defaultPreset: SessionPreset
    public var defaultObjective: String
    public var isRecurring: Bool
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        defaultPreset: SessionPreset = .medium,
        defaultObjective: String = "",
        isRecurring: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.defaultPreset = defaultPreset
        self.defaultObjective = defaultObjective
        self.isRecurring = isRecurring
        self.updatedAt = updatedAt
    }

    public static func defaultTasks() -> [StudyTask] {
        [
            StudyTask(
                title: "Deep Reading",
                defaultPreset: .medium,
                defaultObjective: "Read without checking feeds",
                isRecurring: true
            ),
            StudyTask(
                title: "Problem Sets & Practice",
                defaultPreset: .medium,
                defaultObjective: "Complete one full problem set",
                isRecurring: true
            ),
            StudyTask(
                title: "Exam Review",
                defaultPreset: .deep,
                defaultObjective: "Review core concepts and practice questions",
                isRecurring: true
            ),
            StudyTask(
                title: "Writing & Notes",
                defaultPreset: .short,
                defaultObjective: "Draft and organize key notes",
                isRecurring: true
            )
        ]
    }
}
