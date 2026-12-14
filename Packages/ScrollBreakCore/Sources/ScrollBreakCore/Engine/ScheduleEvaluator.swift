import Foundation

/// Evaluates recurring study schedules against calendar dates and times.
public struct ScheduleEvaluator: Sendable {
    public init() {}

    /// Returns all enabled schedules that are currently active at `date`.
    public func activeSchedules(in schedules: [FocusSchedule], at date: Date, calendar: Calendar = .current) -> [FocusSchedule] {
        schedules.filter { isScheduleActive($0, at: date, calendar: calendar) }
    }

    /// Checks whether a single schedule is active at `date`.
    public func isScheduleActive(_ schedule: FocusSchedule, at date: Date, calendar: Calendar = .current) -> Bool {
        guard schedule.isEnabled, !schedule.weekdays.isEmpty else {
            return false
        }

        let components = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard
            let weekdayRaw = components.weekday,
            let currentWeekday = Weekday(rawValue: weekdayRaw),
            let hour = components.hour,
            let minute = components.minute
        else {
            return false
        }

        let currentMinutes = hour * 60 + minute
        let startMinutes = schedule.startTime.minutesFromMidnight
        let endMinutes = schedule.endTime.minutesFromMidnight

        if !schedule.crossesMidnight {
            return schedule.weekdays.contains(currentWeekday)
                && currentMinutes >= startMinutes
                && currentMinutes < endMinutes
        } else {
            // Same-day evening window: e.g. 22:00 -> 23:59 on scheduled weekday
            if schedule.weekdays.contains(currentWeekday) && currentMinutes >= startMinutes {
                return true
            }
            // Overnight morning window: e.g. 00:00 -> 06:00 when yesterday was a scheduled weekday
            guard let yesterdayDate = calendar.date(byAdding: .day, value: -1, to: date),
                  let yesterdayRaw = calendar.dateComponents([.weekday], from: yesterdayDate).weekday,
                  let yesterdayWeekday = Weekday(rawValue: yesterdayRaw) else {
                return false
            }
            return schedule.weekdays.contains(yesterdayWeekday) && currentMinutes < endMinutes
        }
    }

    /// Computes the next upcoming schedule start after `date`, if any enabled schedule exists.
    public func nextScheduledStart(
        in schedules: [FocusSchedule],
        after date: Date,
        calendar: Calendar = .current
    ) -> (schedule: FocusSchedule, startDate: Date)? {
        var best: (schedule: FocusSchedule, startDate: Date)?

        for schedule in schedules where schedule.isEnabled && !schedule.weekdays.isEmpty {
            for dayOffset in 0...7 {
                guard let candidateDay = calendar.date(byAdding: .day, value: dayOffset, to: date),
                      let weekdayRaw = calendar.dateComponents([.weekday], from: candidateDay).weekday,
                      let weekday = Weekday(rawValue: weekdayRaw),
                      schedule.weekdays.contains(weekday) else {
                    continue
                }

                var comps = calendar.dateComponents([.year, .month, .day], from: candidateDay)
                comps.hour = schedule.startTime.hour
                comps.minute = schedule.startTime.minute
                comps.second = 0

                if let candidateStart = calendar.date(from: comps), candidateStart > date {
                    if best == nil || candidateStart < best!.startDate {
                        best = (schedule, candidateStart)
                    }
                    break
                }
            }
        }

        return best
    }
}
