import RecallTutorCore
import SwiftUI

/// A question with the right answer, the student's answer, and what to learn from it.
struct AnsweredQuestionView: View {
    let question: QuizQuestion
    let chosenIndex: Int
    let feedback: String

    var body: some View {
        VStack(spacing: 14) {
            Text(question.question)
                .font(.serifDisplay(size: 17))
                .foregroundStyle(Theme.textPrimary.opacity(0.55))
                .multilineTextAlignment(.center)

            VStack(spacing: 10) {
                ForEach(question.answers.indices, id: \.self) { index in
                    AnswerButtonView(
                        text: question.answers[index].text, index: index, state: state(of: index), action: {})
                }
            }

            feedbackCard
        }
    }

    private func state(of index: Int) -> AnswerButtonView.RevealState {
        if question.answers[index].isCorrect { return .revealedCorrect }
        return index == chosenIndex ? .revealedWrong : .revealedDimmed
    }

    private var feedbackCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("FEEDBACK")
                .font(.appBody(size: 13, weight: .medium))
                .tracking(0.5)
                .foregroundStyle(Theme.textTertiary)
            if feedback.isEmpty {
                ProgressView().tint(Theme.accent)
            } else {
                Text(feedback)
                    .font(.appBody(size: 17))
                    .italic()
                    .lineSpacing(5)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: 12))
        .shadow(color: .black.opacity(0.035), radius: 10, y: 4)
    }
}
