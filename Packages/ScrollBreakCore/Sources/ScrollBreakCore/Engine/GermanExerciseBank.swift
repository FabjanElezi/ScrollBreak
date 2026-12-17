import Foundation

public enum GermanExerciseCategory: String, Codable, CaseIterable, Sendable {
    case vocabulary = "Vocabulary"
    case articles = "Articles (der / die / das)"
    case verbs = "Verbs"
    case study = "University & Study"
}

public struct GermanWordQuestion: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let category: GermanExerciseCategory
    public let prompt: String
    public let hint: String?
    public let correctAnswer: String
    public let options: [String]
    public let exampleSentence: String

    public init(
        id: String,
        category: GermanExerciseCategory,
        prompt: String,
        hint: String? = nil,
        correctAnswer: String,
        options: [String],
        exampleSentence: String
    ) {
        self.id = id
        self.category = category
        self.prompt = prompt
        self.hint = hint
        self.correctAnswer = correctAnswer
        self.options = options
        self.exampleSentence = exampleSentence
    }
}

/// Curated German vocabulary, article, and study-context exercises used before unlocking a temporary Scroll Pass.
public enum GermanChallengeGenerator {
    public static let defaultTargetCount = 5

    public static func generateSet(count: Int = defaultTargetCount) -> [GermanWordQuestion] {
        let clamped = max(1, min(count, questionBank.count))
        return Array(questionBank.shuffled().prefix(clamped)).map { question in
            GermanWordQuestion(
                id: question.id,
                category: question.category,
                prompt: question.prompt,
                hint: question.hint,
                correctAnswer: question.correctAnswer,
                options: question.options.shuffled(),
                exampleSentence: question.exampleSentence
            )
        }
    }

    public static let questionBank: [GermanWordQuestion] = [
        // Articles (der / die / das)
        GermanWordQuestion(
            id: "art-bibliothek",
            category: .articles,
            prompt: "___ Bibliothek (library)",
            hint: "Feminine noun ending in -thek",
            correctAnswer: "die",
            options: ["der", "die", "das", "den"],
            exampleSentence: "Ich lerne heute in der Bibliothek."
        ),
        GermanWordQuestion(
            id: "art-buch",
            category: .articles,
            prompt: "___ Buch (book)",
            hint: "Neuter noun",
            correctAnswer: "das",
            options: ["der", "die", "das", "dem"],
            exampleSentence: "Das Buch liegt auf dem Schreibtisch."
        ),
        GermanWordQuestion(
            id: "art-schreibtisch",
            category: .articles,
            prompt: "___ Schreibtisch (desk)",
            hint: "Masculine noun (der Tisch)",
            correctAnswer: "der",
            options: ["der", "die", "das", "ein"],
            exampleSentence: "Mein Laptop steht auf dem Schreibtisch."
        ),
        GermanWordQuestion(
            id: "art-pruefung",
            category: .articles,
            prompt: "___ Prüfung (exam)",
            hint: "Nouns ending in -ung are feminine",
            correctAnswer: "die",
            options: ["der", "die", "das", "des"],
            exampleSentence: "Die Prüfung beginnt um neun Uhr."
        ),
        GermanWordQuestion(
            id: "art-studium",
            category: .articles,
            prompt: "___ Studium (university studies)",
            hint: "Nouns ending in -um are neuter",
            correctAnswer: "das",
            options: ["der", "die", "das", "den"],
            exampleSentence: "Das Studium macht mir Spaß."
        ),
        GermanWordQuestion(
            id: "art-vorlesung",
            category: .articles,
            prompt: "___ Vorlesung (lecture)",
            hint: "Ends in -ung",
            correctAnswer: "die",
            options: ["der", "die", "das", "dem"],
            exampleSentence: "Die Vorlesung dauert neunzig Minuten."
        ),
        GermanWordQuestion(
            id: "art-termin",
            category: .articles,
            prompt: "___ Termin (appointment)",
            hint: "Masculine noun",
            correctAnswer: "der",
            options: ["der", "die", "das", "eine"],
            exampleSentence: "Der Termin ist am Donnerstagvormittag."
        ),
        GermanWordQuestion(
            id: "art-ziel",
            category: .articles,
            prompt: "___ Ziel (goal / objective)",
            hint: "Neuter noun",
            correctAnswer: "das",
            options: ["der", "die", "das", "die (Pl.)"],
            exampleSentence: "Mein Ziel ist konzentriertes Arbeiten."
        ),
        GermanWordQuestion(
            id: "art-pause",
            category: .articles,
            prompt: "___ Pause (break)",
            hint: "Feminine noun ending in -e",
            correctAnswer: "die",
            options: ["der", "die", "das", "ein"],
            exampleSentence: "Nach fünfzig Minuten mache ich eine Pause."
        ),
        GermanWordQuestion(
            id: "art-fokus",
            category: .articles,
            prompt: "___ Fokus (focus)",
            hint: "Masculine noun",
            correctAnswer: "der",
            options: ["der", "die", "das", "die (Pl.)"],
            exampleSentence: "Der Fokus bleibt auf der Aufgabe."
        ),
        GermanWordQuestion(
            id: "art-ergebnis",
            category: .articles,
            prompt: "___ Ergebnis (result)",
            hint: "Nouns ending in -nis are often neuter",
            correctAnswer: "das",
            options: ["der", "die", "das", "den"],
            exampleSentence: "Das Ergebnis war sehr gut."
        ),
        GermanWordQuestion(
            id: "art-aufgabe",
            category: .articles,
            prompt: "___ Aufgabe (task / assignment)",
            hint: "Feminine noun ending in -e",
            correctAnswer: "die",
            options: ["der", "die", "das", "dem"],
            exampleSentence: "Diese Aufgabe ist bis Freitag fällig."
        ),

        // University & Study Vocabulary
        GermanWordQuestion(
            id: "uni-zusammenfassung",
            category: .study,
            prompt: "What does \"die Zusammenfassung\" mean?",
            hint: "Useful before exams",
            correctAnswer: "Summary",
            options: ["Summary", "Schedule", "Scholarship", "Deadline"],
            exampleSentence: "Ich schreibe eine kurze Zusammenfassung."
        ),
        GermanWordQuestion(
            id: "uni-frist",
            category: .study,
            prompt: "What does \"die Frist\" mean?",
            hint: "Time limit for submitting work",
            correctAnswer: "Deadline",
            options: ["Deadline", "Break", "Notebook", "Grade"],
            exampleSentence: "Die Frist für die Abgabe endet heute."
        ),
        GermanWordQuestion(
            id: "uni-abschlussarbeit",
            category: .study,
            prompt: "What does \"die Abschlussarbeit\" mean?",
            hint: "Final academic paper",
            correctAnswer: "Thesis / final paper",
            options: ["Thesis / final paper", "Entrance exam", "Study group", "Class schedule"],
            exampleSentence: "Sie schreibt gerade ihre Abschlussarbeit."
        ),
        GermanWordQuestion(
            id: "uni-stundenplan",
            category: .study,
            prompt: "How do you say \"timetable / class schedule\" in German?",
            hint: "Literally hours-plan",
            correctAnswer: "der Stundenplan",
            options: ["der Stundenplan", "das Wörterbuch", "die Vorlesung", "der Ausweis"],
            exampleSentence: "Mein Stundenplan ist am Dienstag voll."
        ),
        GermanWordQuestion(
            id: "uni-anwesenheit",
            category: .study,
            prompt: "What does \"die Anwesenheit\" mean?",
            hint: "Opposite of absence",
            correctAnswer: "Attendance / presence",
            options: ["Attendance / presence", "Permission", "Research", "Grading"],
            exampleSentence: "Im Seminar besteht Anwesenheitspflicht."
        ),
        GermanWordQuestion(
            id: "uni-fortschritt",
            category: .study,
            prompt: "What does \"der Fortschritt\" mean?",
            hint: "Forward step",
            correctAnswer: "Progress",
            options: ["Progress", "Delay", "Mistake", "Result"],
            exampleSentence: "Jede Lerneinheit bringt Fortschritt."
        ),
        GermanWordQuestion(
            id: "uni-ablenkung",
            category: .study,
            prompt: "What does \"die Ablenkung\" mean?",
            hint: "What ScrollBreak helps reduce",
            correctAnswer: "Distraction",
            options: ["Distraction", "Motivation", "Concentration", "Assignment"],
            exampleSentence: "Ohne Ablenkung arbeite ich doppelt so schnell."
        ),
        GermanWordQuestion(
            id: "uni-gewohnheit",
            category: .study,
            prompt: "What does \"die Gewohnheit\" mean?",
            hint: "Something you do regularly",
            correctAnswer: "Habit",
            options: ["Habit", "Exception", "Goal", "Success"],
            exampleSentence: "Gutes Lernen ist eine tägliche Gewohnheit."
        ),
        GermanWordQuestion(
            id: "uni-notiz",
            category: .study,
            prompt: "How do you say \"note\" (written reminder) in German?",
            hint: "Closely resembles the English word",
            correctAnswer: "die Notiz",
            options: ["die Notiz", "die Prüfung", "das Fach", "der Stift"],
            exampleSentence: "Ich mache mir eine kurze Notiz."
        ),
        GermanWordQuestion(
            id: "uni-fach",
            category: .study,
            prompt: "What does \"das Fach\" mean in a school or university context?",
            hint: "e.g. Informatik oder Mathematik",
            correctAnswer: "Subject / course",
            options: ["Subject / course", "Backpack", "Pencil", "Semester break"],
            exampleSentence: "Informatik ist mein Lieblingsfach."
        ),

        // Core Verbs
        GermanWordQuestion(
            id: "verb-wiederholen",
            category: .verbs,
            prompt: "What does \"wiederholen\" mean?",
            hint: "Important for spaced repetition",
            correctAnswer: "To repeat / review",
            options: ["To repeat / review", "To forget", "To interrupt", "To postpone"],
            exampleSentence: "Wir müssen die Vokabeln regelmäßig wiederholen."
        ),
        GermanWordQuestion(
            id: "verb-aufschieben",
            category: .verbs,
            prompt: "What does \"aufschieben\" mean?",
            hint: "Procrastinating",
            correctAnswer: "To postpone / put off",
            options: ["To postpone / put off", "To finish early", "To underline", "To translate"],
            exampleSentence: "Schiebe wichtige Aufgaben nicht auf."
        ),
        GermanWordQuestion(
            id: "verb-verstehen",
            category: .verbs,
            prompt: "How do you say \"to understand\" in German?",
            hint: "Uses prefix ver-",
            correctAnswer: "verstehen",
            options: ["verstehen", "vergessen", "versprechen", "verlassen"],
            exampleSentence: "Jetzt kann ich die Regel besser verstehen."
        ),
        GermanWordQuestion(
            id: "verb-beenden",
            category: .verbs,
            prompt: "What does \"beenden\" mean?",
            hint: "Think of \"Ende\"",
            correctAnswer: "To finish / end",
            options: ["To finish / end", "To begin", "To pause", "To plan"],
            exampleSentence: "Ich möchte zuerst dieses Kapitel beenden."
        ),
        GermanWordQuestion(
            id: "verb-nachdenken",
            category: .verbs,
            prompt: "What does \"nachdenken\" mean?",
            hint: "Take a moment before acting",
            correctAnswer: "To reflect / think about",
            options: ["To reflect / think about", "To hurry", "To scroll", "To complain"],
            exampleSentence: "Lass uns kurz darüber nachdenken."
        ),
        GermanWordQuestion(
            id: "verb-erreichen",
            category: .verbs,
            prompt: "What does \"erreichen\" mean?",
            hint: "Used with goals (Ziele)",
            correctAnswer: "To reach / achieve",
            options: ["To reach / achieve", "To cancel", "To divide", "To lose"],
            exampleSentence: "Du kannst dein Tagesziel heute erreichen."
        ),
        GermanWordQuestion(
            id: "verb-vorbereiten",
            category: .verbs,
            prompt: "What does \"vorbereiten\" mean?",
            hint: "Done before a presentation or test",
            correctAnswer: "To prepare",
            options: ["To prepare", "To attend", "To cancel", "To borrow"],
            exampleSentence: "Ich bereite die Präsentation für morgen vor."
        ),
        GermanWordQuestion(
            id: "verb-ausruhen",
            category: .verbs,
            prompt: "What does \"sich ausruhen\" mean?",
            hint: "What a healthy break is for",
            correctAnswer: "To rest / take a breather",
            options: ["To rest / take a breather", "To stress out", "To rush", "To study harder"],
            exampleSentence: "Nach dem Lernen sollte man sich kurz ausruhen."
        ),

        // Everyday & Practical Vocabulary
        GermanWordQuestion(
            id: "voc-ausdauer",
            category: .vocabulary,
            prompt: "What does \"die Ausdauer\" mean?",
            hint: "Helps you stay with a long 90-min session",
            correctAnswer: "Stamina / perseverance",
            options: ["Stamina / perseverance", "Luck", "Speed", "Impatience"],
            exampleSentence: "Mit Ausdauer schafft man schwierige Themen."
        ),
        GermanWordQuestion(
            id: "voc-aufmerksamkeit",
            category: .vocabulary,
            prompt: "What does \"die Aufmerksamkeit\" mean?",
            hint: "Your most valuable study resource",
            correctAnswer: "Attention",
            options: ["Attention", "Advertisement", "Boredom", "Curiosity"],
            exampleSentence: "Schütze deine Aufmerksamkeit vor endlosen Feeds."
        ),
        GermanWordQuestion(
            id: "voc-rechtzeitig",
            category: .vocabulary,
            prompt: "What does \"rechtzeitig\" mean?",
            hint: "Before the deadline",
            correctAnswer: "In time / on time",
            options: ["In time / on time", "Too late", "Rarely", "Carelessly"],
            exampleSentence: "Wir sind rechtzeitig fertig geworden."
        ),
        GermanWordQuestion(
            id: "voc-sinnvoll",
            category: .vocabulary,
            prompt: "What does \"sinnvoll\" mean?",
            hint: "Opposite of pointless",
            correctAnswer: "Meaningful / sensible",
            options: ["Meaningful / sensible", "Pointless", "Expensive", "Noisy"],
            exampleSentence: "Eine bewusste Pause ist sinnvoll."
        ),
        GermanWordQuestion(
            id: "voc-gleichzeitig",
            category: .vocabulary,
            prompt: "What does \"gleichzeitig\" mean?",
            hint: "At the same moment",
            correctAnswer: "Simultaneously / at the same time",
            options: ["Simultaneously / at the same time", "Afterwards", "Separately", "Tomorrow"],
            exampleSentence: "Man kann nicht gleichzeitig tief lernen und chatten."
        ),
        GermanWordQuestion(
            id: "voc-ruhe",
            category: .vocabulary,
            prompt: "What does \"die Ruhe\" mean?",
            hint: "What a quiet desk brings",
            correctAnswer: "Calm / quiet",
            options: ["Calm / quiet", "Noise", "Stress", "Movement"],
            exampleSentence: "In der Ruhe liegt die Kraft."
        ),
        GermanWordQuestion(
            id: "voc-entscheidung",
            category: .vocabulary,
            prompt: "What does \"die Entscheidung\" mean?",
            hint: "Choosing study over scrolling",
            correctAnswer: "Decision",
            options: ["Decision", "Excuse", "Question", "Habit"],
            exampleSentence: "Das war eine bewusste Entscheidung."
        ),
        GermanWordQuestion(
            id: "voc-zuverlaessig",
            category: .vocabulary,
            prompt: "What does \"zuverlässig\" mean?",
            hint: "Someone you can count on",
            correctAnswer: "Reliable",
            options: ["Reliable", "Tired", "Confused", "Temporary"],
            exampleSentence: "Ein klarer Plan macht das Lernen zuverlässig."
        ),
        GermanWordQuestion(
            id: "voc-bewusst",
            category: .vocabulary,
            prompt: "What does \"bewusst\" mean?",
            hint: "Doing something intentionally",
            correctAnswer: "Conscious / intentional",
            options: ["Conscious / intentional", "Accidental", "Automatic", "Unaware"],
            exampleSentence: "Mach lieber eine bewusste Pause statt endlos zu scrollen."
        ),
        GermanWordQuestion(
            id: "voc-taeglich",
            category: .vocabulary,
            prompt: "How do you say \"daily\" in German?",
            hint: "Derived from \"Tag\"",
            correctAnswer: "täglich",
            options: ["täglich", "monatlich", "manchmal", "gestern"],
            exampleSentence: "Kleine Schritte täglich zahlen sich aus."
        ),
        GermanWordQuestion(
            id: "voc-selbststaendig",
            category: .vocabulary,
            prompt: "What does \"selbstständig\" mean?",
            hint: "Working on your own",
            correctAnswer: "Independent / self-directed",
            options: ["Independent / self-directed", "Dependent", "Carefree", "Slow"],
            exampleSentence: "Selbstständiges Lernen braucht klare Struktur."
        ),
        GermanWordQuestion(
            id: "voc-erfahrung",
            category: .vocabulary,
            prompt: "What does \"die Erfahrung\" mean?",
            hint: "Knowledge gained over time",
            correctAnswer: "Experience",
            options: ["Experience", "Explanation", "Condition", "Prediction"],
            exampleSentence: "Übung und Erfahrung machen den Unterschied."
        )
    ]
}
