import RecallTutorCore
import SwiftUI

/// A quiz on the lecture, over the whole screen.
struct QuizView: View {
    @Environment(LectureModel.self) private var lecture
    let quiz: QuizModel

    private var game: QuizGame { quiz.game }
    private var showsControls: Bool { quiz.phase == .question || quiz.phase == .reveal }

    var body: some View {
        ZStack {
            Theme.page.ignoresSafeArea()

            VStack(spacing: 0) {
                header
                ScrollView {
                    content
                        .padding(16)
                        .frame(maxWidth: .infinity)
                }
                if showsControls { controls }
            }

            if quiz.isLoading, quiz.phase != .intro {
                Theme.page.opacity(0.85).ignoresSafeArea()
                loadingRow("Loading…")
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let reviewed = game.reviewed {
            AnsweredQuestionView(
                question: reviewed.question, chosenIndex: reviewed.chosenIndex, feedback: reviewed.feedback)
        } else {
            switch quiz.phase {
            case .intro:
                intro
            case .question:
                if let question = game.question { questionView(question) }
            case .reveal:
                if let question = game.question, let chosenIndex = game.chosenIndex {
                    VStack(spacing: 14) {
                        AnsweredQuestionView(question: question, chosenIndex: chosenIndex, feedback: game.feedback)
                        if let message = quiz.errorMessage { errorText(message) }
                    }
                }
            case .scorecard:
                ScorecardView(
                    score: game.score, total: QuizGame.questionCount, streak: game.streak,
                    mastery: quiz.masteryChange, onReturnToHome: lecture.close, onGoDeeper: lecture.goDeeper)
                    .padding(.top, 40)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text("Pop Quiz")
                .font(.serifDisplay(size: 22))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            if quiz.phase != .scorecard {
                Text("Question \((game.reviewedIndex ?? game.index) + 1) of \(QuizGame.questionCount)")
                    .font(.appBody(size: 17))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textTertiary)
            }
            CircleButton("Close quiz", systemImage: "xmark", action: lecture.endQuiz)
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
    }

    // MARK: - Controls

    private var controls: some View {
        NavigationCapsule {
            ChevronButton(.back, isEnabled: game.canGoBack) {
                withAnimation(.easeOut(duration: 0.15)) { quiz.goBack() }
            }
            Spacer()
            if let tutor = quiz.voiceTutor { VoiceControlBar(tutor: tutor) }
            Spacer()
            if game.reviewed != nil {
                ChevronButton(.next) {
                    withAnimation(.easeOut(duration: 0.15)) { quiz.goForward() }
                }
            } else if quiz.phase == .reveal {
                ProminentNextButton(title: game.isLastQuestion ? "Results" : nil) { quiz.next() }
            } else {
                ChevronButton(.next, isEnabled: false) {}
            }
        }
    }

    // MARK: - Intro

    private var intro: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 100)
            Text("Pop Quiz")
                .font(.serifDisplay(size: 22, weight: .light))
                .foregroundStyle(Theme.textSecondary)
            Text("“\(quiz.introLine)”")
                .font(.appBody(size: 17))
                .italic()
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: 320)
            if quiz.isLoading {
                loadingRow("Writing a quiz for you…")
            }
            if let message = quiz.errorMessage {
                errorText(message)
                Button("Try again") { quiz.next() }
                    .font(.appBody(size: 17, weight: .medium))
                    .foregroundStyle(.white)
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accentStrong)
            }
        }
    }

    private func loadingRow(_ label: LocalizedStringKey) -> some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.large).tint(Theme.accent)
            Text(label)
                .font(.appBody(size: 17))
                .foregroundStyle(Theme.textTertiary)
        }
    }

    private func errorText(_ message: String) -> some View {
        Text(message)
            .font(.appBody(size: 17))
            .foregroundStyle(Theme.danger)
            .multilineTextAlignment(.center)
    }

    // MARK: - Question

    private func questionView(_ question: QuizQuestion) -> some View {
        VStack(spacing: 18) {
            FuseTimerView(startedAt: quiz.questionShownAt, duration: QuizGame.timeLimit)

            Text("“\(question.hostIntro)”")
                .font(.appBody(size: 17))
                .italic()
                .foregroundStyle(Theme.textTertiary)
                .multilineTextAlignment(.center)

            Text(question.question)
                .font(.serifDisplay(size: 22))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.top, 2)

            DifficultyBadge(difficulty: question.difficulty)

            Spacer(minLength: 16)

            VStack(spacing: 10) {
                ForEach(question.answers.indices, id: \.self) { index in
                    AnswerButtonView(text: question.answers[index].text, index: index, state: .idle) {
                        quiz.answer(index)
                    }
                }
            }
        }
    }
}

private struct DifficultyBadge: View {
    let difficulty: QuizDifficulty

    private var colors: (fill: Color, text: Color) {
        switch difficulty {
        case .warmup: (Theme.emeraldFill, Theme.correctText)
        case .solid: (Theme.amberFill, Theme.amberText)
        case .tricky: (Theme.roseFill, Theme.wrongText)
        }
    }

    var body: some View {
        Text(difficulty.label)
            .font(.appBody(size: 13, weight: .semibold))
            .foregroundStyle(colors.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(colors.fill, in: .capsule)
    }
}
