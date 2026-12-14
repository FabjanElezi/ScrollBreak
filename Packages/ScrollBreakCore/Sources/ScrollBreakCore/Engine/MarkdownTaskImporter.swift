import Foundation

/// Represents a parsed study task preview extracted from a Markdown study plan.
public struct ParsedStudyTaskItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var preset: SessionPreset
    public var rawMinutes: Int
    public var objective: String
    public var isSelected: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        preset: SessionPreset,
        rawMinutes: Int,
        objective: String = "",
        isSelected: Bool = true
    ) {
        self.id = id
        self.title = title
        self.preset = preset
        self.rawMinutes = rawMinutes
        self.objective = objective
        self.isSelected = isSelected
    }

    public func toStudyTask() -> StudyTask {
        StudyTask(
            title: title,
            defaultPreset: preset,
            defaultObjective: objective,
            isRecurring: true
        )
    }
}

private enum MarkdownSectionKind {
    case taskOriented
    case nonTaskReference
    case neutral
}

private struct TableColumnMap {
    let taskIndex: Int?
    let durationIndex: Int?
    let objectiveIndex: Int?
    let statusIndex: Int?
    let isTaskTable: Bool
}

/// Analyzes Markdown study notes, schedules, and checklists to extract only real actionable tasks.
public struct MarkdownTaskImporter: Sendable {
    public static let taskFormatTemplate = """
    Format my study tasks for ScrollBreak as a Markdown checklist with duration and optional objective:
    - [ ] Task Name (50m) - Specific objective
    - [ ] Task Name (25m) - Specific objective
    """

    public init() {}

    public func parse(_ markdown: String) -> [ParsedStudyTaskItem] {
        let lines = markdown.components(separatedBy: .newlines)
        var results: [ParsedStudyTaskItem] = []
        var seenTitles: Set<String> = []
        var sectionKind: MarkdownSectionKind = .neutral
        var inCodeFence = false
        var inHTMLComment = false
        var index = 0

        func appendIfUnique(_ item: ParsedStudyTaskItem) {
            let key = item.title
                .lowercased()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, seenTitles.insert(key).inserted else { return }
            results.append(item)
        }

        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespacesAndNewlines)

            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inCodeFence.toggle()
                index += 1
                continue
            }
            if inCodeFence {
                index += 1
                continue
            }

            if trimmed.contains("<!--") {
                if !trimmed.contains("-->") {
                    inHTMLComment = true
                }
                index += 1
                continue
            }
            if inHTMLComment {
                if trimmed.contains("-->") {
                    inHTMLComment = false
                }
                index += 1
                continue
            }

            guard !trimmed.isEmpty else {
                index += 1
                continue
            }

            if trimmed.hasPrefix("#") {
                sectionKind = classifyHeading(trimmed)
                index += 1
                continue
            }

            // Collect contiguous Markdown tables so headers and columns can be analyzed together.
            if isTableLine(trimmed) {
                var tableBlock: [String] = []
                while index < lines.count {
                    let row = lines[index].trimmingCharacters(in: .whitespacesAndNewlines)
                    guard isTableLine(row) else { break }
                    tableBlock.append(row)
                    index += 1
                }
                for item in parseTableBlock(tableBlock, sectionKind: sectionKind) {
                    appendIfUnique(item)
                }
                continue
            }

            if let listItem = parseListOrPlainLine(trimmed, sectionKind: sectionKind) {
                appendIfUnique(listItem)
            }
            index += 1
        }

        return results
    }

    // MARK: - Section Classification

    private func classifyHeading(_ headingLine: String) -> MarkdownSectionKind {
        let heading = headingLine
            .drop { $0 == "#" }
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        let nonTaskKeywords = [
            "note", "warning", "callout", "reminder", "packing", "bring",
            "logistics", "timetable", "schedule", "itinerary", "travel",
            "flight", "train", "exam date", "exam info", "exams", "rooms",
            "reference", "metadata", "links", "resources", "rules", "info"
        ]
        if nonTaskKeywords.contains(where: { heading.contains($0) }) {
            return .nonTaskReference
        }

        let taskKeywords = [
            "task", "todo", "to-do", "to do", "action", "study plan",
            "focus", "homework", "assignment", "prep", "preparation",
            "deliverable", "priority", "priorities", "checklist",
            "deadline", "must do", "goals", "missions"
        ]
        if taskKeywords.contains(where: { heading.contains($0) }) {
            return .taskOriented
        }

        return .neutral
    }

    // MARK: - Table Analysis

    private func isTableLine(_ line: String) -> Bool {
        line.hasPrefix("|") && line.filter({ $0 == "|" }).count >= 2
    }

    private func isTableSeparator(_ line: String) -> Bool {
        let stripped = line.replacingOccurrences(of: "|", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ":", with: "")
            .trimmingCharacters(in: .whitespaces)
        return stripped.isEmpty
    }

    private func splitTableCells(_ line: String) -> [String] {
        line.split(separator: "|", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private func parseTableBlock(_ rows: [String], sectionKind: MarkdownSectionKind) -> [ParsedStudyTaskItem] {
        guard !rows.isEmpty else { return [] }

        var columnMap: TableColumnMap?
        var bodyStartIndex = 0

        if rows.count >= 2, isTableSeparator(rows[1]) {
            let headers = splitTableCells(rows[0])
            columnMap = analyzeTableHeaders(headers)
            bodyStartIndex = 2
        }

        var items: [ParsedStudyTaskItem] = []

        for rowIndex in bodyStartIndex..<rows.count {
            let line = rows[rowIndex]
            if isTableSeparator(line) { continue }

            let cells = splitTableCells(line)
            guard !cells.isEmpty else { continue }

            if let map = columnMap {
                // Reference tables (timetables, exam codes, travel schedules) only yield rows with explicit `[ ]` checkboxes.
                let checkboxCellIndex = cells.firstIndex(where: { hasUncheckedCheckbox($0) })
                guard map.isTaskTable || checkboxCellIndex != nil else { continue }

                if let statusIdx = map.statusIndex, statusIdx < cells.count, isCompletedMarker(cells[statusIdx]) {
                    continue
                }

                guard let titleIdx = checkboxCellIndex ?? map.taskIndex, titleIdx < cells.count else { continue }
                let rawTitleCell = cells[titleIdx]
                if isCompletedMarker(rawTitleCell) { continue }

                let hadCheckbox = hasUncheckedCheckbox(rawTitleCell)
                let cleanedCell = stripCheckboxPrefix(from: rawTitleCell)
                let rowJoined = cells.joined(separator: " ")

                let durationSource = (map.durationIndex.flatMap { $0 < cells.count ? cells[$0] : nil }) ?? rowJoined
                let extractedMinutes = extractMinutes(from: durationSource) ?? extractMinutes(from: rowJoined)

                var candidateObjective = ""
                if let objIdx = map.objectiveIndex, objIdx < cells.count, objIdx != titleIdx {
                    candidateObjective = stripCheckboxPrefix(from: cells[objIdx])
                } else if map.taskIndex == nil, cells.count >= 2 {
                    let nextIdx = titleIdx == 0 ? 1 : 0
                    candidateObjective = stripCheckboxPrefix(from: cells[nextIdx])
                }

                if let item = buildTaskItem(
                    rawTitle: cleanedCell,
                    rawObjective: candidateObjective,
                    extractedMinutes: extractedMinutes,
                    hadCheckbox: hadCheckbox,
                    originalLine: line,
                    sectionKind: sectionKind
                ) {
                    items.append(item)
                }
            } else {
                // Headerless table: require an explicit unchecked checkbox or an explicit duration token.
                let checkboxCellIndex = cells.firstIndex(where: { hasUncheckedCheckbox($0) })
                let joined = cells.joined(separator: " ")
                let extractedMinutes = extractMinutes(from: joined)
                guard checkboxCellIndex != nil || extractedMinutes != nil else { continue }

                let titleIdx = checkboxCellIndex ?? cells.firstIndex(where: {
                    !isPureClockOrDate($0) && !isCourseOrExamCode($0) && !isPlaceholder($0)
                }) ?? 0
                let rawTitleCell = cells[titleIdx]
                if isCompletedMarker(rawTitleCell) { continue }

                let hadCheckbox = hasUncheckedCheckbox(rawTitleCell)
                let cleanedCell = stripCheckboxPrefix(from: rawTitleCell)

                var objective = ""
                if cells.count >= 3 {
                    let candidate = stripCheckboxPrefix(from: cells[2])
                    if extractMinutes(from: candidate) == nil { objective = candidate }
                } else if cells.count == 2 {
                    let otherIdx = titleIdx == 0 ? 1 : 0
                    let candidate = stripCheckboxPrefix(from: cells[otherIdx])
                    if extractMinutes(from: candidate) == nil { objective = candidate }
                }

                if let item = buildTaskItem(
                    rawTitle: cleanedCell,
                    rawObjective: objective,
                    extractedMinutes: extractedMinutes,
                    hadCheckbox: hadCheckbox,
                    originalLine: line,
                    sectionKind: sectionKind
                ) {
                    items.append(item)
                }
            }
        }

        return items
    }

    private func analyzeTableHeaders(_ headers: [String]) -> TableColumnMap {
        let lowerHeaders = headers.map { $0.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) }

        let taskHeaderTerms = [
            "task", "study task", "to-do", "todo", "action", "assignment",
            "deliverable", "goal", "focus", "work", "activity", "prep"
        ]
        let secondaryTaskTerms = ["topic", "subject", "item", "title"]
        let durationHeaderTerms = ["duration", "mins", "minutes", "length", "estimate", "est", "hours"]
        let objectiveHeaderTerms = ["objective", "notes", "note", "details", "description", "scope", "outcome"]
        let statusHeaderTerms = ["status", "done", "completed", "state"]
        let referenceHeaderTerms = [
            "code", "id", "exam", "date", "when", "day", "slot", "room",
            "hall", "location", "where", "city", "train", "flight", "departure",
            "arrival", "course code", "module", "start", "end", "clock"
        ]

        let taskIdx = lowerHeaders.firstIndex(where: { h in taskHeaderTerms.contains(where: { h.contains($0) }) })
            ?? lowerHeaders.firstIndex(where: { h in secondaryTaskTerms.contains(where: { h == $0 }) })
        let durationIdx = lowerHeaders.firstIndex(where: { h in durationHeaderTerms.contains(where: { h.contains($0) }) })
        let objectiveIdx = lowerHeaders.firstIndex(where: { h in objectiveHeaderTerms.contains(where: { h.contains($0) }) })
        let statusIdx = lowerHeaders.firstIndex(where: { h in statusHeaderTerms.contains(where: { h.contains($0) }) })

        let hasExplicitTaskHeader = lowerHeaders.contains(where: { h in
            taskHeaderTerms.contains(where: { h.contains($0) })
        }) || (taskIdx != nil && !lowerHeaders.contains(where: { h in
            referenceHeaderTerms.contains(where: { h.contains($0) })
        }))

        return TableColumnMap(
            taskIndex: taskIdx,
            durationIndex: durationIdx,
            objectiveIndex: objectiveIdx,
            statusIndex: statusIdx,
            isTaskTable: hasExplicitTaskHeader
        )
    }

    // MARK: - List & Line Analysis

    private func parseListOrPlainLine(
        _ line: String,
        sectionKind: MarkdownSectionKind
    ) -> ParsedStudyTaskItem? {
        if isCompletedMarker(line) {
            return nil
        }

        // Ignore blockquotes (`> ...`) unless they explicitly contain an unchecked task box.
        var working = line
        if working.hasPrefix(">") {
            let unwrapped = working.drop { $0 == ">" || $0 == " " }
            guard hasUncheckedCheckbox(String(unwrapped)) else { return nil }
            working = String(unwrapped)
        }

        let hadCheckbox = hasUncheckedCheckbox(working)
        var cleaned = stripCheckboxPrefix(from: working)
        var matchedListSyntax = hadCheckbox

        if !matchedListSyntax {
            let listPrefixes = [
                #"^[-*•]\s+"#,
                #"^\d+[.)]\s+"#
            ]
            for pattern in listPrefixes {
                if let regex = try? NSRegularExpression(pattern: pattern),
                   let match = regex.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)),
                   let range = Range(match.range, in: cleaned) {
                    cleaned.removeSubrange(range)
                    matchedListSyntax = true
                    break
                }
            }
        }

        let extractedMinutes = extractMinutes(from: cleaned)

        // Plain prose paragraphs are ignored unless they explicitly specify a focus duration.
        if !matchedListSyntax && extractedMinutes == nil {
            return nil
        }

        // In reference/notes sections (e.g. `## Notes`, `## Packing`), ignore plain bullets without `[ ]` or duration.
        if sectionKind == .nonTaskReference && !hadCheckbox && extractedMinutes == nil {
            return nil
        }

        let (rawTitle, rawObjective) = splitTitleAndObjective(cleaned)
        return buildTaskItem(
            rawTitle: rawTitle,
            rawObjective: rawObjective,
            extractedMinutes: extractedMinutes,
            hadCheckbox: hadCheckbox,
            originalLine: line,
            sectionKind: sectionKind
        )
    }

    // MARK: - Task Construction & Filtering

    private func buildTaskItem(
        rawTitle: String,
        rawObjective: String,
        extractedMinutes: Int?,
        hadCheckbox: Bool,
        originalLine: String,
        sectionKind: MarkdownSectionKind
    ) -> ParsedStudyTaskItem? {
        if isStrikethrough(rawTitle) { return nil }

        let title = normalizeDisplayText(stripDurationTokens(from: rawTitle))
        var objective = normalizeDisplayText(stripDurationTokens(from: rawObjective))

        guard isValidTaskTitle(
            title,
            originalLine: originalLine,
            hadCheckbox: hadCheckbox,
            hadExplicitDuration: extractedMinutes != nil,
            sectionKind: sectionKind
        ) else {
            return nil
        }

        if isPlaceholder(objective) || isPureClockOrDate(objective) || isCourseOrExamCode(objective) {
            objective = ""
        }

        let minutes = extractedMinutes ?? inferMinutes(for: title, objective: objective)
        let preset = Self.closestPreset(forMinutes: minutes)

        return ParsedStudyTaskItem(
            title: title,
            preset: preset,
            rawMinutes: minutes,
            objective: objective
        )
    }

    private func isValidTaskTitle(
        _ title: String,
        originalLine: String,
        hadCheckbox: Bool,
        hadExplicitDuration: Bool,
        sectionKind: MarkdownSectionKind
    ) -> Bool {
        guard title.count >= 3 else { return false }
        guard title.rangeOfCharacter(from: .letters) != nil else { return false }

        if isWarningOrNoteCallout(title) || isWarningOrNoteCallout(originalLine) {
            return false
        }
        if isPlaceholder(title) || isPureClockOrDate(title) || isCourseOrExamCode(title) {
            return false
        }

        // Packing / physical carry reminders (`Bring pen + paper`) are not study/work focus blocks.
        if !hadExplicitDuration && isLogisticsOrPackingReminder(title) {
            return false
        }

        // Without checkbox or duration, reject single-word locations/labels (e.g., `Amsterdam`, `Monday`).
        let words = title.split(whereSeparator: \.isWhitespace)
        if !hadCheckbox && !hadExplicitDuration && words.count == 1 {
            return false
        }

        // In reference/notes sections, even checkbox/table entries must look genuinely actionable unless duration-tagged.
        if sectionKind == .nonTaskReference && !hadCheckbox && !hadExplicitDuration {
            return false
        }

        return true
    }

    private func isWarningOrNoteCallout(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let emojiPrefixes = ["⚠️", "⚠", "ℹ️", "ℹ", "💡", "📌", "📎", "📝", "🚫", "❌", "✅", "🛑", "🔺", "🔸"]
        if emojiPrefixes.contains(where: { trimmed.hasPrefix($0) }) {
            return true
        }
        let lower = trimmed.lowercased()
        let notePrefixes = ["note:", "notes:", "warning:", "reminder:", "info:", "tip:", "important:", "fyi:", "caution:"]
        return notePrefixes.contains(where: { lower.hasPrefix($0) })
    }

    private func isPlaceholder(_ text: String) -> Bool {
        let lower = text
            .lowercased()
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".-–—:/")))
        let placeholders: Set<String> = [
            "", "nothing", "nothing planned", "nothing planned yet", "no plan",
            "none", "n/a", "na", "tbd", "tba", "todo", "free", "empty",
            "rest", "rest day", "day off", "no tasks", "pending"
        ]
        return placeholders.contains(lower)
    }

    private func isPureClockOrDate(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [
            // `18:00`, `22:20`, `14:00–18:00`, `14:00–18:00 E146`
            #"^(?:[A-Za-z]{3,9},?\s+)?\d{1,2}[:.]\d{2}(?:\s*[–—-]\s*\d{1,2}[:.]\d{2})?(?:\s+[A-Za-z]?\d{2,4}[A-Za-z]?)?$"#,
            // Date labels like `Mon 14`, `Thu 17 Dec`, `2026-12-14`, `14/12`
            #"^(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*,?\s+\d{1,2}(?:\s+[A-Za-z]{3,9})?$"#,
            #"^\d{4}-\d{2}-\d{2}$"#,
            #"^\d{1,2}[./]\d{1,2}(?:[./]\d{2,4})?$"#
        ]
        for pattern in patterns {
            if trimmed.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
                return true
            }
        }
        return false
    }

    private func isCourseOrExamCode(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Examples: `58210`, `58116 CS4`, `E146`, `CS101`
        let patterns = [
            #"^\d{2,6}(?:\s+[A-Za-z]{1,6}\d{0,3})?$"#,
            #"^[A-Za-z]{1,4}\d{1,4}$"#
        ]
        return patterns.contains {
            trimmed.range(of: $0, options: .regularExpression) != nil
        }
    }

    private func isLogisticsOrPackingReminder(_ text: String) -> Bool {
        let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = [
            "bring ", "pack ", "take with ", "remember to bring ",
            "don't forget to bring ", "wear ", "arrive at ", "leave at ", "depart "
        ]
        return prefixes.contains(where: { lower.hasPrefix($0) })
    }

    private func isCompletedMarker(_ text: String) -> Bool {
        let lower = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.hasPrefix("- [x]")
            || lower.hasPrefix("* [x]")
            || lower.hasPrefix("• [x]")
            || lower.hasPrefix("[x]")
            || lower.range(of: #"^\d+[.)]\s*\[x\]"#, options: .regularExpression) != nil
            || lower == "done"
            || lower == "completed"
            || lower == "finished"
            || isStrikethrough(lower)
    }

    private func isStrikethrough(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("~~") && trimmed.hasSuffix("~~") && trimmed.count > 4
    }

    private func hasUncheckedCheckbox(_ text: String) -> Bool {
        let pattern = #"^(?:[-*•]\s+|\d+[.)]\s+)?\[\s*\]\s*"#
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
            .range(of: pattern, options: .regularExpression) != nil
    }

    private func stripCheckboxPrefix(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^(?:[-*•]\s+|\d+[.)]\s+)?\[\s*\]\s*"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
           let range = Range(match.range, in: trimmed) {
            var copy = trimmed
            copy.removeSubrange(range)
            return copy.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    // MARK: - Duration & Text Normalization

    private func inferMinutes(for title: String, objective: String) -> Int {
        let combined = "\(title) \(objective)".lowercased()

        // Quick errands, emails, submissions, flashcards, or lookups map well to 25 minutes.
        let quickTerms = [
            "buy ", "email", "mail", "send ", "submit", "upload", "register",
            "re-registration", "certificate", "book ", "order ", "pay ",
            "flashcard", "quiz", "skim ", "reply ", "call ", "confirm "
        ]
        if combined.contains("@") || quickTerms.contains(where: { combined.contains($0) }) {
            return 25
        }

        // Multi-chapter / multi-lecture exam prep, case studies, essays, or builds default to 90 minutes.
        let deepTerms = [
            "case", "project", "thesis", "presentation", "mock exam",
            "past paper", "problem set", "full exam", "deep dive", "implement"
        ]
        let lectureCommaCount = title.filter { $0 == "," }.count
        if deepTerms.contains(where: { combined.contains($0) }) || lectureCommaCount >= 2 {
            return 90
        }

        return 50
    }

    private func splitTitleAndObjective(_ text: String) -> (String, String) {
        let separators = [" — ", " – ", " - ", ": "]
        for sep in separators {
            if let range = text.range(of: sep) {
                let left = String(text[..<range.lowerBound])
                let right = String(text[range.upperBound...])
                return (left, right)
            }
        }
        return (text, "")
    }

    private func extractMinutes(from text: String) -> Int? {
        // Match hours e.g. `1.5h`, `1 hour`, `2 hrs`
        let hourPattern = #"(?i)(\d+(?:\.\d+)?)\s*(?:hours?|hrs?|h)\b"#
        if let regex = try? NSRegularExpression(pattern: hourPattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let numRange = Range(match.range(at: 1), in: text),
           let hours = Double(text[numRange]) {
            return max(10, Int((hours * 60.0).rounded()))
        }

        // Match minutes e.g. `25m`, `50 min`, `90 minutes`
        let minPattern = #"(?i)(\d+)\s*(?:minutes?|mins?|m)\b"#
        if let regex = try? NSRegularExpression(pattern: minPattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let numRange = Range(match.range(at: 1), in: text),
           let mins = Int(text[numRange]) {
            return max(5, mins)
        }

        return nil
    }

    private func stripDurationTokens(from text: String) -> String {
        var result = text
        let patterns = [
            #"(?i)\(\s*\d+(?:\.\d+)?\s*(?:minutes?|mins?|m|hours?|hrs?|h)\s*\)"#,
            #"(?i)\[\s*\d+(?:\.\d+)?\s*(?:minutes?|mins?|m|hours?|hrs?|h)\s*\]"#,
            #"(?i)\b\d+(?:\.\d+)?\s*(?:minutes?|mins?|m|hours?|hrs?|h)\b"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(result.startIndex..., in: result)
                result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "")
            }
        }
        return result
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-–—:,")))
    }

    private func normalizeDisplayText(_ text: String) -> String {
        var cleaned = text

        // Replace Markdown links `[Label](url)` with `Label`.
        if let regex = try? NSRegularExpression(pattern: #"\[([^\]]+)\]\(([^)]+)\)"#) {
            let range = NSRange(cleaned.startIndex..., in: cleaned)
            cleaned = regex.stringByReplacingMatches(in: cleaned, range: range, withTemplate: "$1")
        }

        return cleaned
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func closestPreset(forMinutes minutes: Int) -> SessionPreset {
        switch minutes {
        case ..<38:
            return .short // 25 min
        case 38..<70:
            return .medium // 50 min
        default:
            return .deep // 90 min
        }
    }
}
