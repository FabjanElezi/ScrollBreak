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

    @Test("Filters out schedule tables, times, codes, warnings, and placeholders from real-world notes")
    func filtersNonTaskScheduleAndNoteLines() {
        let md = """
        # Semester & Weekly Plan

        ## Exam Schedule
        | Code | Course | Date | Room |
        | --- | --- | --- | --- |
        | 58210 | Software Engineering | 14:00–18:00 E146 | E146 |
        | 58116 CS4 | Computer Security 4 | Thu 17 | TBD |

        ## Weekend Plan
        | Time | City | Plan |
        | --- | --- | --- |
        | 18:00 | Amsterdam | Nothing planned yet |
        | 22:20 | Aachen | Train back |

        ## Notes & Reminders
        - Bring pen + paper
        - ⚠️ CS4 presentation is Thu 17 or Fri 18. Exact slot not in my notes -> check it doesn't clash
        > Remember to charge laptop before exam

        ## Action Items
        - [ ] Buy the gift (Douglas, Adalbertstr. 37)
        - [ ] Bachelor certificate -> stu@fh-aachen.de before Wed 23 (if not done yet), otherwise no re-registration for the summer semester
        - [ ] Prepare L2, L3, L5, L6, L7 + the Schichtblick case
        - [x] Register for winter exam
        """

        let items = importer.parse(md)
        #expect(items.count == 3)
        #expect(items[0].title == "Buy the gift (Douglas, Adalbertstr. 37)")
        #expect(items[0].preset == .short)

        #expect(items[1].title.hasPrefix("Bachelor certificate -> stu@fh-aachen.de"))
        #expect(items[1].preset == .short)

        #expect(items[2].title == "Prepare L2, L3, L5, L6, L7 + the Schichtblick case")
        #expect(items[2].preset == .deep)
    }

    @Test("Extracts task column instead of time column when table has both Time and Task headers")
    func parsesTimeAndTaskTableUsingHeaders() {
        let md = """
        | Time | Task | Notes | Duration |
        | --- | --- | --- | --- |
        | 09:00 | Solve past paper 2024 | Focus on SQL joins | 90m |
        | 14:00 | Nothing planned yet | Free | |
        """

        let items = importer.parse(md)
        #expect(items.count == 1)
        #expect(items[0].title == "Solve past paper 2024")
        #expect(items[0].objective == "Focus on SQL joins")
        #expect(items[0].preset == .deep)
    }
}
