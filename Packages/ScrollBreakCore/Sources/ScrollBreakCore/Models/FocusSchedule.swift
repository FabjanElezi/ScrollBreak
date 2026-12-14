import Foundation

/// Calendar weekday (1 = Sunday ... 7 = Saturday, matching Foundation's Calendar.component(.weekday)).
public enum Weekday: Int, Codable, CaseIterable, Sendable, Comparable, Identifiable {
    case sunday = 1
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7

    public var id: Int { rawValue }

    /// Standard Monday-first ordering for UI display.
    public static let mondayFirstOrder: [Weekday] = [
        .monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday
    ]

    public var shortName: String {
        switch self {
        case .sunday: return "Sun"
        case .monday: return "Mon"
        case .tuesday: return "Tue"
        case .wednesday: return "Wed"
        case .thursday: return "Thu"
        case .friday: return "Fri"
        case .saturday: return "Sat"
        }
    }

    public var singleLetter: String {
        switch self {
        case .sunday: return "S"
        case .monday: return "M"
        case .tuesday: return "T"
        case .wednesday: return "W"
        case .thursday: return "T"
        case .friday: return "F"
        case .saturday: return "S"
        }
    }

    public static func < (lhs: Weekday, rhs: Weekday) -> Bool {
        let lIndex = mondayFirstOrder.firstIndex(of: lhs) ?? lhs.rawValue
        let rIndex = mondayFirstOrder.firstIndex(of: rhs) ?? rhs.rawValue
        return lIndex < rIndex
    }
}

/// Time of day represented in 24-hour clock components.
public struct ScheduleTime: Codable, Sendable, Equatable, Hashable, Comparable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = min(23, max(0, hour))
        self.minute = min(59, max(0, minute))
    }

    public var minutesFromMidnight: Int {
        hour * 60 + minute
    }

    public func dateComponents() -> DateComponents {
        DateComponents(hour: hour, minute: minute)
    }

    public func formattedString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        let date = Calendar.current.date(from: comps) ?? Date()
        return DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
    }

    public static func < (lhs: ScheduleTime, rhs: ScheduleTime) -> Bool {
        lhs.minutesFromMidnight < rhs.minutesFromMidnight
    }
}

/// A recurring study blocking schedule.
public struct FocusSchedule: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var name: String
    public var weekdays: Set<Weekday>
    public var startTime: ScheduleTime
    public var endTime: ScheduleTime
    public var isEnabled: Bool
    public var strictMode: Bool
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        weekdays: Set<Weekday>,
        startTime: ScheduleTime,
        endTime: ScheduleTime,
        isEnabled: Bool = true,
        strictMode: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.weekdays = weekdays
        self.startTime = startTime
        self.endTime = endTime
        self.isEnabled = isEnabled
        self.strictMode = strictMode
        self.updatedAt = updatedAt
    }

    /// True when the schedule crosses midnight (e.g. 22:00 to 06:00).
    public var crossesMidnight: Bool {
        endTime <= startTime
    }

    public var orderedWeekdays: [Weekday] {
        weekdays.sorted()
    }

    public var weekdaySummary: String {
        let ordered = orderedWeekdays
        if ordered.count == 7 { return "Every day" }
        let weekdaysOnly: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
        if weekdays == weekdaysOnly { return "Weekdays" }
        let weekendOnly: Set<Weekday> = [.saturday, .sunday]
        if weekdays == weekendOnly { return "Weekends" }
        if ordered.isEmpty { return "No days selected" }
        return ordered.map(\.shortName).joined(separator: ", ")
    }

    public static func defaultStudySchedules() -> [FocusSchedule] {
        [
            FocusSchedule(
                name: "Morning Deep Study",
                weekdays: [.monday, .tuesday, .wednesday, .thursday, .friday],
                startTime: ScheduleTime(hour: 9, minute: 0),
                endTime: ScheduleTime(hour: 12, minute: 0),
                isEnabled: false,
                strictMode: false
            ),
            FocusSchedule(
                name: "Evening Study Block",
                weekdays: [.monday, .tuesday, .wednesday, .thursday, .sunday],
                startTime: ScheduleTime(hour: 19, minute: 0),
                endTime: ScheduleTime(hour: 22, minute: 0),
                isEnabled: false,
                strictMode: false
            )
        ]
    }
}
