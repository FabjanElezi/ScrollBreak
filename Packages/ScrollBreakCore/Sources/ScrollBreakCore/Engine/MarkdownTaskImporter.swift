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

/// Parses Markdown files or pasted study lists into structured ScrollBreak study tasks.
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

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            // Skip markdown headings and table separator rows
            if trimmed.hasPrefix("#") || isTableSeparator(trimmed) {
                continue
            }

            if trimmed.hasPrefix("|") && trimmed.contains("|") {
                if let tableItem = parseTableRow(trimmed) {
                    results.append(tableItem)
                }
                continue
            }

            if let listItem = parseListOrPlainLine(trimmed) {
                results.append(listItem)
            }
        }

        return results
    }

    private func isTableSeparator(_ line: String) -> Bool {
        let stripped = line.replacingOccurrences(of: "|", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ":", with: "")
            .trimmingCharacters(in: .whitespaces)
        return stripped.isEmpty
    }

    private func parseTableRow(_ line: String) -> ParsedStudyTaskItem? {
        let cells = line
            .split(separator: "|", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !cells.isEmpty else { return nil }

        // Skip table header rows
        let firstLower = cells[0].lowercased()
        if firstLower == "task" || firstLower == "title" || firstLower == "study task" {
            return nil
        }

        let joined = cells.joined(separator: " ")
        let minutes = extractMinutes(from: joined) ?? 50
        let preset = Self.closestPreset(forMinutes: minutes)

        let title = stripDurationTokens(from: cells[0])
        guard !title.isEmpty else { return nil }

        var objective = ""
        if cells.count >= 3 {
            objective = stripDurationTokens(from: cells[2])
        } else if cells.count == 2 {
            let secondClean = stripDurationTokens(from: cells[1])
            if !secondClean.isEmpty {
                objective = secondClean
            }
        }

        return ParsedStudyTaskItem(
            title: title,
            preset: preset,
            rawMinutes: minutes,
            objective: objective
        )
    }

    private func parseListOrPlainLine(_ line: String) -> ParsedStudyTaskItem? {
        var cleaned = line

        // Skip completed markdown checkboxes `- [x]` or `[X]`
        if cleaned.lowercased().hasPrefix("- [x]") || cleaned.lowercased().hasPrefix("* [x]") {
            return nil
        }

        // Strip list prefixes: `- [ ] `, `* [ ] `, `- `, `* `, `• `, `1. `, `1) `
        let listPrefixes = [
            #"^[-*•]\s*\[\s*\]\s*"#,
            #"^[-*•]\s+"#,
            #"^\d+[.)]\s+"#
        ]
        var matchedListSyntax = false
        for pattern in listPrefixes {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)),
               let range = Range(match.range, in: cleaned) {
                cleaned.removeSubrange(range)
                matchedListSyntax = true
                break
            }
        }

        // Ignore prose paragraphs unless they are list items or explicitly specify a duration
        let extractedMinutes = extractMinutes(from: cleaned)
        if !matchedListSyntax && extractedMinutes == nil {
            return nil
        }

        let minutes = extractedMinutes ?? 50
        let preset = Self.closestPreset(forMinutes: minutes)

        // Split optional objective via ` — `, ` - `, or `: `
        let (rawTitle, rawObjective) = splitTitleAndObjective(cleaned)
        let title = stripMarkdownFormatting(stripDurationTokens(from: rawTitle))
        let objective = stripMarkdownFormatting(stripDurationTokens(from: rawObjective))

        guard !title.isEmpty else { return nil }

        return ParsedStudyTaskItem(
            title: title,
            preset: preset,
            rawMinutes: minutes,
            objective: objective
        )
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
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-–—:,")))
    }

    private func stripMarkdownFormatting(_ text: String) -> String {
        text
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "`", with: "")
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
