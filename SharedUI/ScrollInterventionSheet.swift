import ScrollBreakCore
import SwiftUI

/// Calm, non-judgmental anti-doomscrolling intervention triggered when the user taps "I want to scroll".
public struct ScrollInterventionSheet: View {
    @Environment(\.dismiss) private var dismiss

    public let session: FocusSession
    public let onReturnToStudy: () -> Void
    public let onProceedToEndFlow: () -> Void

    @State private var pauseRemaining: Int = 10
    @State private var reflectionNote: String = ""

    private let prompts = [
        "What are you hoping to find if you open feeds right now?",
        "Most scrolling urges peak within a minute and pass.",
        "Is this a genuine break you planned, or an automatic reflex?"
    ]

    public init(
        session: FocusSession,
        onReturnToStudy: @escaping () -> Void,
        onProceedToEndFlow: @escaping () -> Void
    ) {
        self.session = session
        self.onReturnToStudy = onReturnToStudy
        self.onProceedToEndFlow = onProceedToEndFlow
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "lungs.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(ScrollBreakTheme.accent)
                    .symbolEffect(.pulse, isActive: pauseRemaining > 0)

                Text("Pause for a Moment")
                    .font(.title3.weight(.semibold))

                // Current objective reminder
                VStack(alignment: .leading, spacing: 6) {
                    Text("YOUR CURRENT FOCUS")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                    Text(session.taskTitle ?? session.title)
                        .font(.headline)
                    if let objective = session.objective, !objective.isEmpty {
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

                // Reflection prompt
                VStack(alignment: .leading, spacing: 8) {
                    Text(prompts[session.interventionsCount % prompts.count])
                        .font(.subheadline.weight(.medium))
                    TextField("Optional check-in note (e.g., feeling stuck on problem 3)", text: $reflectionNote)
                        .textFieldStyle(.roundedBorder)
                }
                .scrollBreakCard(padding: 16)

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

                Spacer()
            }
            .padding(22)
            .background {
                ScrollBreakBackdropView(isBlockingActive: true)
            }
            .navigationTitle("Check-In")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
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
        .frame(width: 440, height: 500)
        #endif
    }
}
