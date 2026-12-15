import Foundation

/// Minimal privacy-preserving time interval extracted from a calendar commitment.
public struct CalendarBusyBlock: Equatable, Sendable {
    public let startDate: Date
    public let endDate: Date

    public init(startDate: Date, endDate: Date) {
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
    }

    public var durationMinutes: Int {
        max(0, Int((endDate.timeIntervalSince(startDate) / 60.0).rounded()))
    }
}

public enum BusynessLevel: String, Sendable, Equatable {
    case light = "Light"
    case balanced = "Balanced"
    case busy = "Busy"
    case packed = "Packed"
}

/// Analyzed busyness summary for a single calendar day.
public struct CalendarDaySummary: Equatable, Sendable {
    public let date: Date
    public let dayLabel: String
    public let busyMinutes: Int
    public let openStudyMinutes: Int
    public let level: BusynessLevel
    public let headline: String

    public init(
        date: Date,
        dayLabel: String,
        busyMinutes: Int,
        openStudyMinutes: Int,
        level: BusynessLevel,
        headline: String
    ) {
        self.date = date
        self.dayLabel = dayLabel
        self.busyMinutes = busyMinutes
        self.openStudyMinutes = openStudyMinutes
        self.level = level
        self.headline = headline
    }
}

/// Recommended study block computed from calendar free gaps and transition buffers.
public struct StudyWindowSuggestion: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let startDate: Date
    public let endDate: Date
    public let recommendedPreset: SessionPreset
    public let dayLabel: String
    public let reason: String
    public let score: Int

    public init(
        id: UUID = UUID(),
        startDate: Date,
        endDate: Date,
        recommendedPreset: SessionPreset,
        dayLabel: String,
        reason: String,
        score: Int
    ) {
        self.id = id
        self.startDate = startDate
        self.endDate = endDate
        self.recommendedPreset = recommendedPreset
        self.dayLabel = dayLabel
        self.reason = reason
        self.score = score
    }

    public func toFocusSchedule(calendar: Calendar = .current) -> FocusSchedule {
        let startComps = calendar.dateComponents([.hour, .minute], from: startDate)
        let endComps = calendar.dateComponents([.hour, .minute], from: endDate)
        let weekdayNum = calendar.component(.weekday, from: startDate)
        let weekday = Weekday(rawValue: weekdayNum) ?? .monday

        return FocusSchedule(
            name: "\(dayLabel) Study (\(recommendedPreset.title))",
            weekdays: [weekday],
            startTime: ScheduleTime(hour: startComps.hour ?? 14, minute: startComps.minute ?? 0),
            endTime: ScheduleTime(hour: endComps.hour ?? 15, minute: endComps.minute ?? 0),
            isEnabled: true
        )
    }
}

public struct CalendarAnalysisReport: Equatable, Sendable {
    public let generatedAt: Date
    public let todaySummary: CalendarDaySummary
    public let tomorrowSummary: CalendarDaySummary
    public let suggestions: [StudyWindowSuggestion]

    public init(
        generatedAt: Date = Date(),
        todaySummary: CalendarDaySummary,
        tomorrowSummary: CalendarDaySummary,
        suggestions: [StudyWindowSuggestion]
    ) {
        self.generatedAt = generatedAt
        self.todaySummary = todaySummary
        self.tomorrowSummary = tomorrowSummary
        self.suggestions = suggestions
    }
}

/// On-device analyzer that inspects busy time blocks (without importing raw events)
/// to measure daily workload and recommend realistic study sessions.
public struct CalendarStudyAdvisor: Sendable {
    public let dayStartHour: Int
    public let dayEndHour: Int
    public let transitionBufferMinutes: Int

    public init(
        dayStartHour: Int = 8,
        dayEndHour: Int = 22,
        transitionBufferMinutes: Int = 15
    ) {
        self.dayStartHour = dayStartHour
        self.dayEndHour = dayEndHour
        self.transitionBufferMinutes = max(0, transitionBufferMinutes)
    }

    public func analyze(
        busyBlocks: [CalendarBusyBlock],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> CalendarAnalysisReport {
        let todayStart = calendar.startOfDay(for: now)
        let tomorrowStart = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? todayStart.addingTimeInterval(86400)

        let todayResult = analyzeDay(
            dayStart: todayStart,
            dayLabel: "Today",
            now: now,
            busyBlocks: busyBlocks,
            calendar: calendar
        )
        let tomorrowResult = analyzeDay(
            dayStart: tomorrowStart,
            dayLabel: "Tomorrow",
            now: tomorrowStart,
            busyBlocks: busyBlocks,
            calendar: calendar
        )

        let combinedSuggestions = (todayResult.suggestions + tomorrowResult.suggestions)
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                return $0.startDate < $1.startDate
            }
            .prefix(5)

        return CalendarAnalysisReport(
            generatedAt: now,
            todaySummary: todayResult.summary,
            tomorrowSummary: tomorrowResult.summary,
            suggestions: Array(combinedSuggestions)
        )
    }

    private func analyzeDay(
        dayStart: Date,
        dayLabel: String,
        now: Date,
        busyBlocks: [CalendarBusyBlock],
        calendar: Calendar
    ) -> (summary: CalendarDaySummary, suggestions: [StudyWindowSuggestion]) {
        let windowStart = calendar.date(bySettingHour: dayStartHour, minute: 0, second: 0, of: dayStart) ?? dayStart
        let windowEnd = calendar.date(bySettingHour: dayEndHour, minute: 30, second: 0, of: dayStart)
            ?? dayStart.addingTimeInterval(TimeInterval(dayEndHour) * 3600 + 1800)

        let clipped = busyBlocks.compactMap { block -> CalendarBusyBlock? in
            let s = max(block.startDate, windowStart)
            let e = min(block.endDate, windowEnd)
            guard e > s else { return nil }
            return CalendarBusyBlock(startDate: s, endDate: e)
        }
        let mergedBusy = mergeIntervals(clipped)
        let busyMinutes = mergedBusy.reduce(0) { $0 + $1.durationMinutes }

        let totalWakingMinutes = max(60, Int(windowEnd.timeIntervalSince(windowStart) / 60.0))
        let totalOpenMinutes = max(0, totalWakingMinutes - busyMinutes)

        let effectiveStart = max(windowStart, roundUpTo5Minutes(now, calendar: calendar))
        let freeGaps = computeFreeGaps(
            from: effectiveStart,
            to: windowEnd,
            busy: mergedBusy
        )

        let openRemainingMinutes = freeGaps.reduce(0) { $0 + $1.durationMinutes }
        let level: BusynessLevel
        switch busyMinutes {
        case ..<180: level = .light
        case 180..<330: level = .balanced
        case 330..<480: level = .busy
        default: level = .packed
        }

        let suggestions = freeGaps.compactMap { gap -> StudyWindowSuggestion? in
            scoreGap(gap, dayLabel: dayLabel, isToday: calendar.isDate(dayStart, inSameDayAs: now), calendar: calendar)
        }

        let headline: String
        if let top = suggestions.max(by: { $0.score < $1.score }) {
            let startText = DateFormatter.localizedString(from: top.startDate, dateStyle: .none, timeStyle: .short)
            headline = "\(level.rawValue) schedule · Best \(top.recommendedPreset.title) slot at \(startText)"
        } else if openRemainingMinutes < 30 {
            headline = "\(level.rawValue) schedule · No 30m+ study gaps left"
        } else {
            headline = "\(level.rawValue) schedule · \(formatHoursMinutes(totalOpenMinutes)) open"
        }

        let summary = CalendarDaySummary(
            date: dayStart,
            dayLabel: dayLabel,
            busyMinutes: busyMinutes,
            openStudyMinutes: totalOpenMinutes,
            level: level,
            headline: headline
        )

        return (summary, suggestions)
    }

    private func mergeIntervals(_ blocks: [CalendarBusyBlock]) -> [CalendarBusyBlock] {
        guard !blocks.isEmpty else { return [] }
        let sorted = blocks.sorted { $0.startDate < $1.startDate }
        var result: [CalendarBusyBlock] = [sorted[0]]
        for block in sorted.dropFirst() {
            if let last = result.last, block.startDate <= last.endDate {
                result[result.count - 1] = CalendarBusyBlock(
                    startDate: last.startDate,
                    endDate: max(last.endDate, block.endDate)
                )
            } else {
                result.append(block)
            }
        }
        return result
    }

    private func computeFreeGaps(
        from start: Date,
        to end: Date,
        busy: [CalendarBusyBlock]
    ) -> [CalendarBusyBlock] {
        guard end > start else { return [] }
        var gaps: [CalendarBusyBlock] = []
        var cursor = start
        var hadPrecedingEvent = false
        let buffer = TimeInterval(transitionBufferMinutes * 60)

        for block in busy {
            if block.endDate <= cursor {
                hadPrecedingEvent = true
                continue
            }
            if block.startDate > cursor {
                let gapStart = hadPrecedingEvent ? cursor.addingTimeInterval(buffer) : cursor
                let gapEnd = block.startDate.addingTimeInterval(-buffer)
                if gapEnd.timeIntervalSince(gapStart) >= 25 * 60 {
                    gaps.append(CalendarBusyBlock(startDate: gapStart, endDate: gapEnd))
                }
            }
            cursor = max(cursor, block.endDate)
            hadPrecedingEvent = true
        }

        if end > cursor {
            let gapStart = hadPrecedingEvent ? cursor.addingTimeInterval(buffer) : cursor
            if end.timeIntervalSince(gapStart) >= 25 * 60 {
                gaps.append(CalendarBusyBlock(startDate: gapStart, endDate: end))
            }
        }

        return gaps
    }

    private func scoreGap(
        _ gap: CalendarBusyBlock,
        dayLabel: String,
        isToday: Bool,
        calendar: Calendar
    ) -> StudyWindowSuggestion? {
        let mins = gap.durationMinutes
        guard mins >= 25 else { return nil }

        let preset: SessionPreset
        if mins >= 100 {
            preset = .deep
        } else if mins >= 50 {
            preset = .medium
        } else {
            preset = .short
        }

        let startHour = calendar.component(.hour, from: gap.startDate)
        let sessionEnd = gap.startDate.addingTimeInterval(preset.durationSeconds)
        guard sessionEnd <= gap.endDate else { return nil }

        var score = 50
        if preset == .deep { score += 25 }
        else if preset == .medium { score += 18 }
        else { score += 8 }

        if isToday { score += 12 }

        let reason: String
        switch startHour {
        case 8..<12:
            score += 15
            reason = mins >= 100
                ? "Clear morning deep-work window"
                : "High-focus morning gap with buffer"
        case 12..<17:
            score += 12
            reason = mins >= 100
                ? "Uninterrupted afternoon block"
                : "Clean afternoon gap between events"
        case 17..<21:
            score += 8
            reason = "Calm evening study window"
        default:
            score += 2
            reason = "Late-day sprint before wind-down"
        }

        return StudyWindowSuggestion(
            startDate: gap.startDate,
            endDate: sessionEnd,
            recommendedPreset: preset,
            dayLabel: dayLabel,
            reason: reason,
            score: score
        )
    }

    private func roundUpTo5Minutes(_ date: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let minute = comps.minute ?? 0
        let remainder = minute % 5
        let addMinutes = remainder == 0 ? 0 : (5 - remainder)
        let base = calendar.date(from: comps) ?? date
        return base.addingTimeInterval(TimeInterval(addMinutes * 60))
    }

    private func formatHoursMinutes(_ totalMinutes: Int) -> String {
        let h = totalMinutes / 60
        let m = totalMinutes % 60
        if h > 0 && m > 0 { return "\(h)h \(m)m" }
        if h > 0 { return "\(h)h" }
        return "\(m)m"
    }
}
