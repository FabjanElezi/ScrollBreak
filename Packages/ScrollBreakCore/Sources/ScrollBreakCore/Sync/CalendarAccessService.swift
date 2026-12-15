import Foundation
import Observation
#if canImport(EventKit)
import EventKit
#endif

public struct SelectableCalendarInfo: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let sourceTitle: String
    public var isIncluded: Bool

    public init(id: String, title: String, sourceTitle: String, isIncluded: Bool) {
        self.id = id
        self.title = title
        self.sourceTitle = sourceTitle
        self.isIncluded = isIncluded
    }
}

public enum CalendarPermissionState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
    case unavailable

    public var label: String {
        switch self {
        case .notDetermined: return "Not Connected"
        case .authorized: return "Connected (Read-Only Analysis)"
        case .denied: return "Calendar Access Denied"
        case .restricted: return "Calendar Restricted"
        case .unavailable: return "Calendar Unavailable"
        }
    }
}

/// Read-only Apple Calendar bridge that inspects busy intervals only (never importing raw events)
/// for selected calendars so ScrollBreak can analyze daily busyness and recommend study windows.
@MainActor
@Observable
public final class CalendarAccessService {
    public private(set) var permissionState: CalendarPermissionState = .notDetermined
    public private(set) var calendars: [SelectableCalendarInfo] = []
    public private(set) var report: CalendarAnalysisReport?
    public private(set) var lastError: String?

    private static let excludedDefaultsKey = "scrollbreak.calendar.excludedIDs"
    private let advisor = CalendarStudyAdvisor()

    #if canImport(EventKit)
    private let eventStore = EKEventStore()
    #endif

    public init() {
        refreshPermissionAndAnalyzeIfAuthorized()
    }

    public var includedCalendarCount: Int {
        calendars.filter(\.isIncluded).count
    }

    public func refreshPermissionAndAnalyzeIfAuthorized() {
        #if canImport(EventKit)
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess, .authorized:
            permissionState = .authorized
            loadCalendars()
            analyzeSchedule()
        case .denied:
            permissionState = .denied
            report = nil
        case .restricted:
            permissionState = .restricted
            report = nil
        case .writeOnly, .notDetermined:
            permissionState = .notDetermined
            report = nil
        @unknown default:
            permissionState = .unavailable
            report = nil
        }
        #else
        permissionState = .unavailable
        #endif
    }

    public func requestCalendarAccess() async {
        lastError = nil
        #if canImport(EventKit)
        do {
            let granted = try await eventStore.requestFullAccessToEvents()
            if granted {
                permissionState = .authorized
                loadCalendars()
                analyzeSchedule()
            } else {
                refreshPermissionAndAnalyzeIfAuthorized()
            }
        } catch {
            lastError = error.localizedDescription
            refreshPermissionAndAnalyzeIfAuthorized()
        }
        #else
        permissionState = .unavailable
        #endif
    }

    public func setCalendarIncluded(_ calendarID: String, isIncluded: Bool) {
        var excluded = loadExcludedIDs()
        if isIncluded {
            excluded.remove(calendarID)
        } else {
            excluded.insert(calendarID)
        }
        UserDefaults.standard.set(Array(excluded), forKey: Self.excludedDefaultsKey)
        if let idx = calendars.firstIndex(where: { $0.id == calendarID }) {
            calendars[idx].isIncluded = isIncluded
        }
        analyzeSchedule()
    }

    public func analyzeSchedule(now: Date = Date()) {
        guard permissionState == .authorized else {
            report = nil
            return
        }

        #if canImport(EventKit)
        let includedIDs = Set(calendars.filter(\.isIncluded).map(\.id))
        let ekCalendars = eventStore.calendars(for: .event).filter { includedIDs.contains($0.calendarIdentifier) }

        guard !ekCalendars.isEmpty else {
            report = advisor.analyze(busyBlocks: [], now: now)
            return
        }

        let start = Calendar.current.startOfDay(for: now)
        let end = Calendar.current.date(byAdding: .day, value: 2, to: start) ?? start.addingTimeInterval(2 * 86400)
        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: ekCalendars)
        let events = eventStore.events(matching: predicate)

        let busyBlocks: [CalendarBusyBlock] = events.compactMap { event in
            // Carefully ignore all-day reminders, holidays, free events, canceled, and declined invites.
            guard !event.isAllDay else { return nil }
            guard event.status != .canceled else { return nil }
            guard event.availability != .free else { return nil }
            if let attendees = event.attendees,
               attendees.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) {
                return nil
            }
            guard let s = event.startDate, let e = event.endDate, e > s else { return nil }
            return CalendarBusyBlock(startDate: s, endDate: e)
        }

        report = advisor.analyze(busyBlocks: busyBlocks, now: now)
        #endif
    }

    private func loadCalendars() {
        #if canImport(EventKit)
        let storedExcluded = UserDefaults.standard.stringArray(forKey: Self.excludedDefaultsKey)
        var excluded = Set(storedExcluded ?? [])
        let firstRun = (storedExcluded == nil)

        let ekCalendars = eventStore.calendars(for: .event)
        var result: [SelectableCalendarInfo] = []

        for cal in ekCalendars {
            // Skip birthdays and subscribed holiday/read-only feeds automatically on first setup.
            let isNoiseCalendar = (cal.type == .birthday || cal.isSubscribed || cal.type == .subscription)
            if firstRun && isNoiseCalendar {
                excluded.insert(cal.calendarIdentifier)
            }
            result.append(
                SelectableCalendarInfo(
                    id: cal.calendarIdentifier,
                    title: cal.title,
                    sourceTitle: cal.source.title,
                    isIncluded: !excluded.contains(cal.calendarIdentifier)
                )
            )
        }

        if firstRun {
            UserDefaults.standard.set(Array(excluded), forKey: Self.excludedDefaultsKey)
        }

        calendars = result.sorted {
            if $0.sourceTitle != $1.sourceTitle { return $0.sourceTitle < $1.sourceTitle }
            return $0.title < $1.title
        }
        #endif
    }

    private func loadExcludedIDs() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: Self.excludedDefaultsKey) ?? [])
    }
}
