import Foundation
import Testing
@testable import ScrollBreakCore

@Suite("MarkdownTaskImporter Tests")
struct MarkdownTaskImporterTests {
    let importer = MarkdownTaskImporter()

    @Test("Parses markdown checklist with durations and objectives")
    func parseMarkdownChecklist() {
        let md = """
        # Today's Study Plan
        - [ ] **Organic Chemistry** (50m) - Finish Chapter 4 reaction mechanisms
        - [ ] Calculus Problem Set (90 min): Complete integration worksheet
        - [x] Already finished item (25m)
        1. Flashcard Review (25m)
        """

        let items = importer.parse(md)
        #expect(items.count == 3)

        #expect(items[0].title == "Organic Chemistry")
        #expect(items[0].preset == .medium)
        #expect(items[0].objective == "Finish Chapter 4 reaction mechanisms")

        #expect(items[1].title == "Calculus Problem Set")
        #expect(items[1].preset == .deep)
        #expect(items[1].objective == "Complete integration worksheet")

        #expect(items[2].title == "Flashcard Review")
        #expect(items[2].preset == .short)
    }

    @Test("Parses markdown table rows with hour and minute formats")
    func parseMarkdownTable() {
        let md = """
        | Task | Duration | Objective |
        | --- | --- | --- |
        | System Design Notes | 1.5h | Summarize distributed caching |
        | Quick Quiz | 20 min | Practice 15 questions |
        """

        let items = importer.parse(md)
        #expect(items.count == 2)
        #expect(items[0].title == "System Design Notes")
        #expect(items[0].preset == .deep)
        #expect(items[0].rawMinutes == 90)
        #expect(items[0].objective == "Summarize distributed caching")

        #expect(items[1].title == "Quick Quiz")
        #expect(items[1].preset == .short)
    }
}
