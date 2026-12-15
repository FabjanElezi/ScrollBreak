import Foundation
import Testing
@testable import ScrollBreakCore

@Suite("CalendarStudyAdvisor Tests")
struct CalendarStudyAdvisorTests {
    private var fixedCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 3600)!
        return cal
    }

    private func makeTime(_ hour: Int, _ minute: Int, dayOffset: Int = 0) -> Date {
        let base = fixedCalendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: hour, minute: minute))!
        return fixedCalendar.date(byAdding: .day, value: dayOffset, to: base)!
    }

    @Test("Analyzes overlapping busy blocks, adds buffers, and recommends ranked study windows")
    func recommendsOptimalStudyWindows() {
        let advisor = CalendarStudyAdvisor()
        let now = makeTime(9, 0)

        let blocks = [
            // Overlapping morning classes (09:30–11:00 and 10:30–11:30 -> merged 2h busy)
            CalendarBusyBlock(startDate: makeTime(9, 30), endDate: makeTime(11, 0)),
            CalendarBusyBlock(startDate: makeTime(10, 30), endDate: makeTime(11, 30)),
            // Afternoon seminar (14:00–16:00 -> 2h busy)
            CalendarBusyBlock(startDate: makeTime(14, 0), endDate: makeTime(16, 0))
        ]

        let report = advisor.analyze(busyBlocks: blocks, now: now, calendar: fixedCalendar)
        #expect(report.todaySummary.busyMinutes == 240)
        #expect(report.todaySummary.level == .balanced)

        // Between 11:30 and 14:00 with 15m buffers on each side = 11:45–13:45 (2h gap -> 90m Deep Work).
        let midDaySlot = report.suggestions.first {
            $0.dayLabel == "Today" && fixedCalendar.component(.hour, from: $0.startDate) == 11
        }
        #expect(midDaySlot != nil)
        #expect(midDaySlot?.recommendedPreset == .deep)

        let afternoonSlot = report.suggestions.first {
            $0.dayLabel == "Today" && fixedCalendar.component(.hour, from: $0.startDate) == 16
        }
        #expect(afternoonSlot != nil)
        #expect(afternoonSlot?.recommendedPreset == .deep)

        // Converts cleanly into a FocusSchedule.
        if let slot = midDaySlot {
            let sched = slot.toFocusSchedule(calendar: fixedCalendar)
            #expect(sched.isEnabled)
            #expect(sched.startTime.hour == 11)
            #expect(sched.startTime.minute == 45)
        }
    }

    @Test("Packed day skips micro-gaps under 25 minutes")
    func skipsTinyGaps() {
        let advisor = CalendarStudyAdvisor()
        let now = makeTime(8, 0)
        let blocks = [
            CalendarBusyBlock(startDate: makeTime(8, 0), endDate: makeTime(12, 0)),
            CalendarBusyBlock(startDate: makeTime(12, 30), endDate: makeTime(22, 30))
        ]

        let report = advisor.analyze(busyBlocks: blocks, now: now, calendar: fixedCalendar)
        #expect(report.todaySummary.level == .packed)
        #expect(report.suggestions.filter { $0.dayLabel == "Today" }.isEmpty)
    }
}
