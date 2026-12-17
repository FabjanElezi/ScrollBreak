import ScrollBreakCore
import SwiftUI

public enum ScrollInterventionMode: String, Sendable {
    case checkIn
    case germanChallenge
}

/// Calm, non-judgmental anti-doomscrolling intervention and German exercise challenge.
public struct ScrollInterventionSheet: View {
    @Environment(\.dismiss) private var dismiss

    public let session: FocusSession?
    public let blockedAppName: String?
    public let initialMode: ScrollInterventionMode
    public let scrollPassMinutes: Int
    public let strictLockRemaining: TimeInterval?
    public let onReturnToStudy: () -> Void
    public let onProceedToEndFlow: () -> Void
    public let onUnlockScrollPass: (() -> String?)?

    @State private var mode: ScrollInterventionMode
    @State private var pauseRemaining: Int = 10
    @State private var reflectionNote: String = ""

    // German Word Exercise state
    @State private var questions: [GermanWordQuestion] = []
    @State private var currentIndex: Int = 0
    @State private var correctCount: Int = 0
    @State private var selectedOption: String?
    @State private var wasCorrect: Bool?
    @State private var passUnlocked: Bool = false
    @State private var unlockError: String?

    private let targetCorrectCount = GermanChallengeGenerator.defaultTargetCount

    private let prompts = [
        "What are you hoping to find if you open feeds right now?",
        "Most scrolling urges peak within a minute and pass.",
        "Is this a genuine break you planned, or an automatic reflex?"
    ]

    public init(
        session: FocusSession?,
        blockedAppName: String? = nil,
        initialMode: ScrollInterventionMode = .checkIn,
        scrollPassMinutes: Int = 5,
        strictLockRemaining: TimeInterval? = nil,
        onReturnToStudy: @escaping () -> Void,
        onProceedToEndFlow: @escaping () -> Void = {},
        onUnlockScrollPass: (() -> String?)? = nil
    ) {
        self.session = session
        self.blockedAppName = blockedAppName
        self.initialMode = initialMode
        self.scrollPassMinutes = scrollPassMinutes
        self.strictLockRemaining = strictLockRemaining
        self.onReturnToStudy = onReturnToStudy
        self.onProceedToEndFlow = onProceedToEndFlow
        self.onUnlockScrollPass = onUnlockScrollPass
        _mode = State(initialValue: initialMode)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if mode == .checkIn {
                        checkInContent
                    } else {
                        germanChallengeContent
                    }
                }
                .padding(22)
            }
            .background {
                ScrollBreakBackdropView(isBlockingActive: true)
            }
            .navigationTitle(mode == .checkIn ? "Check-In" : "German Challenge")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if mode == .germanChallenge && !passUnlocked {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Reset") {
                            resetChallenge()
                        }
                    }
                }
            }
            .onAppear {
                if questions.isEmpty {
                    resetChallenge()
                }
            }
            .task {
                while pauseRemaining > 0 {
                    try? await Task.sleep(for: .seconds(1))
                    if pauseRemaining > 0 {
                        pauseRemaining -= 1
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 560)
        #endif
    }

    // MARK: - Check-In View

    private var checkInContent: some View {
        VStack(spacing: 18) {
            Image(systemName: "lungs.fill")
                .font(.system(size: 38))
                .foregroundStyle(ScrollBreakTheme.accent)
                .symbolEffect(.pulse, isActive: pauseRemaining > 0)

            Text("Pause for a Moment")
                .font(.title3.weight(.semibold))

            focusReminderCard

            if let session {
                VStack(alignment: .leading, spacing: 8) {
                    Text(prompts[session.interventionsCount % prompts.count])
                        .font(.subheadline.weight(.medium))
                    TextField("Optional check-in note (e.g., feeling stuck on problem 3)", text: $reflectionNote)
                        .textFieldStyle(.roundedBorder)
                }
                .scrollBreakCard(padding: 16)
            }

            if pauseRemaining > 0 {
                Text("Take a breath · \(pauseRemaining)s")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText(countsDown: true))
            }

            VStack(spacing: 10) {
                Button {
                    onReturnToStudy()
                    dismiss()
                } label: {
                    Label("Return to Studying", systemImage: "arrow.uturn.backward")
                        .font(.headline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.activeGreen)

                if onUnlockScrollPass != nil {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            mode = .germanChallenge
                        }
                    } label: {
                        Label("Earn \(scrollPassMinutes)-Min Scroll Pass (German Quiz)", systemImage: "character.book.closed")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                    }
                    .liquidGlassSecondaryButton()
                }

                if session != nil {
                    Button {
                        dismiss()
                        onProceedToEndFlow()
                    } label: {
                        Text(pauseRemaining > 0 ? "Wait \(pauseRemaining)s to consider ending" : "Still want to end session")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .liquidGlassSecondaryButton()
                    .disabled(pauseRemaining > 0)
                }
            }
        }
    }

    // MARK: - German Word Exercise View

    private var germanChallengeContent: some View {
        VStack(spacing: 16) {
            if passUnlocked {
                unlockedPassView
            } else {
                challengeHeader

                if let strictRemaining = strictLockRemaining, strictRemaining > 0 {
                    strictModeNotice(remaining: strictRemaining)
                }

                progressBarRow

                if let question = currentQuestion {
                    questionCard(question)
                }

                if let unlockError {
                    Text(unlockError)
                        .font(.caption)
                        .foregroundStyle(ScrollBreakTheme.cooldownAmber)
                        .multilineTextAlignment(.center)
                }

                Button {
                    onReturnToStudy()
                    dismiss()
                } label: {
                    Label("Never Mind — Back to Studying", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .liquidGlassSecondaryButton()
            }
        }
    }

    private var challengeHeader: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "character.book.closed")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(ScrollBreakTheme.accent)
                Text(blockedAppName.map { "Paused \($0)" } ?? "Earn a Scroll Pass")
                    .font(.title3.weight(.semibold))
            }

            Text(
                isStrictLocked
                    ? "Strict Mode is locked — answer 5 German questions for practice, or return to studying."
                    : "Answer \(targetCorrectCount) German word exercises correctly to unlock a \(scrollPassMinutes)-minute scroll pass."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
    }

    private func strictModeNotice(remaining: TimeInterval) -> some View {
        let mins = max(1, Int(ceil(remaining / 60)))
        return HStack(spacing: 8) {
            Image(systemName: "lock.shield.fill")
                .foregroundStyle(ScrollBreakTheme.cooldownAmber)
            Text("Strict Mode locks scroll passes for \(mins)m more.")
                .font(.caption.weight(.medium))
                .foregroundStyle(ScrollBreakTheme.cooldownAmber)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(ScrollBreakTheme.cooldownAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }

    private var progressBarRow: some View {
        HStack(spacing: 8) {
            ForEach(0..<targetCorrectCount, id: \.self) { index in
                Capsule()
                    .fill(index < correctCount ? ScrollBreakTheme.activeGreen : Color.secondary.opacity(0.25))
                    .frame(height: 7)
                    .animation(.spring(response: 0.3), value: correctCount)
            }
            Text("\(correctCount)/\(targetCorrectCount)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func questionCard(_ question: GermanWordQuestion) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(question.category.rawValue.uppercased())
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(ScrollBreakTheme.accent)
                Spacer()
                if let session {
                    Text(session.taskTitle ?? session.title)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Text(question.prompt)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)

            if let hint = question.hint, !hint.isEmpty {
                Text("Hint: \(hint)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 10) {
                ForEach(question.options, id: \.self) { option in
                    optionButton(option, for: question)
                }
            }

            if let wasCorrect {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: wasCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(wasCorrect ? ScrollBreakTheme.activeGreen : ScrollBreakTheme.cooldownAmber)
                        Text(wasCorrect ? "Richtig! (\(correctCount)/\(targetCorrectCount))" : "Correct answer: \(question.correctAnswer)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(wasCorrect ? ScrollBreakTheme.activeGreen : ScrollBreakTheme.cooldownAmber)
                    }

                    Text("\"\(question.exampleSentence)\"")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        advanceQuestion()
                    } label: {
                        HStack {
                            Text(advanceButtonTitle)
                            Image(systemName: willCompletePass ? "sparkles" : "arrow.right")
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                    }
                    .liquidGlassProminentButton(
                        tint: willCompletePass ? ScrollBreakTheme.activeGreen : ScrollBreakTheme.accent
                    )
                }
                .padding(.top, 4)
            }
        }
        .scrollBreakCard(padding: 18)
    }

    private func optionButton(_ option: String, for question: GermanWordQuestion) -> some View {
        let isAnswered = selectedOption != nil
        let isSelected = selectedOption == option
        let isRightOption = option == question.correctAnswer

        let tint: Color = {
            guard isAnswered else { return .primary }
            if isRightOption { return ScrollBreakTheme.activeGreen }
            if isSelected { return ScrollBreakTheme.cooldownAmber }
            return .secondary
        }()

        let background: Color = {
            guard isAnswered else { return Color.secondary.opacity(0.10) }
            if isRightOption { return ScrollBreakTheme.activeGreen.opacity(0.18) }
            if isSelected { return ScrollBreakTheme.cooldownAmber.opacity(0.16) }
            return Color.secondary.opacity(0.06)
        }()

        return Button {
            selectOption(option, for: question)
        } label: {
            HStack {
                Text(option)
                    .font(.body.weight(.medium))
                    .foregroundStyle(tint)
                Spacer()
                if isAnswered && isRightOption {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(ScrollBreakTheme.activeGreen)
                } else if isAnswered && isSelected && !isRightOption {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(ScrollBreakTheme.cooldownAmber)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        isAnswered && (isRightOption || isSelected) ? tint.opacity(0.5) : Color.secondary.opacity(0.18),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(isAnswered)
    }

    private var unlockedPassView: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 46))
                .foregroundStyle(ScrollBreakTheme.activeGreen)

            Text("\(scrollPassMinutes)-Minute Scroll Pass Unlocked")
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)

            Text(
                blockedAppName.map {
                    "You completed \(targetCorrectCount) German exercises. \($0) and distracting sites are temporarily allowed for \(scrollPassMinutes) minutes, then blocking resumes automatically."
                } ?? "You completed \(targetCorrectCount) German exercises. Blocking is paused for \(scrollPassMinutes) minutes and resumes automatically."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)

            VStack(spacing: 10) {
                Button {
                    dismiss()
                } label: {
                    Label(blockedAppName.map { "You can open \($0) now" } ?? "Done", systemImage: "timer")
                        .font(.headline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.activeGreen)

                Button {
                    onReturnToStudy()
                    dismiss()
                } label: {
                    Label("Actually, Return to Studying", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .liquidGlassSecondaryButton()
            }
        }
        .scrollBreakCard(padding: 20)
    }

    private var focusReminderCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("YOUR CURRENT FOCUS")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
            Text(session?.taskTitle ?? session?.title ?? "Scheduled Study Block")
                .font(.headline)
            if let objective = session?.objective, !objective.isEmpty {
                Text("Objective: \(objective)")
                    .font(.subheadline)
                    .foregroundStyle(ScrollBreakTheme.activeGreen)
            } else {
                Text("You're protecting this study block from automatic scrolling.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 16)
    }

    // MARK: - Helpers

    private var isStrictLocked: Bool {
        (strictLockRemaining ?? 0) > 0
    }

    private var currentQuestion: GermanWordQuestion? {
        guard currentIndex < questions.count else { return nil }
        return questions[currentIndex]
    }

    private var willCompletePass: Bool {
        wasCorrect == true && correctCount >= targetCorrectCount && !isStrictLocked && onUnlockScrollPass != nil
    }

    private var advanceButtonTitle: String {
        if willCompletePass {
            return "Unlock \(scrollPassMinutes)-Min Scroll Pass"
        }
        if isStrictLocked && correctCount >= targetCorrectCount {
            return "Done Practicing — Back to Study"
        }
        return "Next Word"
    }

    private func resetChallenge() {
        questions = GermanChallengeGenerator.generateSet(count: 15)
        currentIndex = 0
        correctCount = 0
        selectedOption = nil
        wasCorrect = nil
        passUnlocked = false
        unlockError = nil
    }

    private func selectOption(_ option: String, for question: GermanWordQuestion) {
        selectedOption = option
        let isRight = option == question.correctAnswer
        wasCorrect = isRight
        if isRight {
            correctCount += 1
        }
    }

    private func advanceQuestion() {
        if correctCount >= targetCorrectCount {
            if isStrictLocked {
                // Keep practicing if Strict Mode is locked
                onReturnToStudy()
                dismiss()
                return
            }
            if let error = onUnlockScrollPass?() {
                unlockError = error
            } else {
                withAnimation(.easeInOut(duration: 0.25)) {
                    passUnlocked = true
                }
            }
            return
        }

        selectedOption = nil
        wasCorrect = nil
        if currentIndex + 1 < questions.count {
            currentIndex += 1
        } else {
            // Append another fresh shuffled batch without resetting progress
            let existingIDs = Set(questions.map(\.id))
            let more = GermanChallengeGenerator.generateSet(count: 15).filter { !existingIDs.contains($0.id) }
            questions.append(contentsOf: more.isEmpty ? GermanChallengeGenerator.generateSet(count: 15) : more)
            currentIndex += 1
        }
    }
}
