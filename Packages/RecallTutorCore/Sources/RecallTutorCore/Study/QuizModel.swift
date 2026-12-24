import Foundation
import Observation

/// What a quiz did for how well a topic is known.
public struct MasteryChange: Sendable {
    public let before: MasteryLevel
    public let after: TopicMastery
}

/// Runs a quiz: gets the questions and the feedback, keeps the time, and tells the voice
/// tutor what's happening.
@MainActor @Observable
public final class QuizModel {
    public enum Phase {
        case intro, question, reveal, scorecard
    }

    public private(set) var game: QuizGame
    public private(set) var phase = Phase.intro
    public private(set) var isLoading = false
    /// Why the next question couldn't be loaded.
    public private(set) var errorMessage: String?
    public private(set) var questionShownAt = Date()
    public private(set) var masteryChange: MasteryChange?

    private let readingLevel: ReadingLevel
    private let tutor: TutorAI
    public let voiceTutor: VoiceTutor?
    @ObservationIgnored private let onFinish: (QuizRecord) -> MasteryChange?

    /// The next question, loaded while the student reads the feedback.
    @ObservationIgnored private var upcoming: Task<QuizQuestion, Error>?
    @ObservationIgnored private var loadingTask: Task<Void, Never>?
    @ObservationIgnored private var feedbackTask: Task<Void, Never>?
    @ObservationIgnored private var timerTask: Task<Void, Never>?

    init(
        game: QuizGame, readingLevel: ReadingLevel, tutor: TutorAI, voiceTutor: VoiceTutor?,
        introLength: Duration = .seconds(2), onFinish: @escaping (QuizRecord) -> MasteryChange?
    ) {
        self.game = game
        self.readingLevel = readingLevel
        self.tutor = tutor
        self.voiceTutor = voiceTutor
        self.onFinish = onFinish
        voiceTutor?.quizStateChanged(isActive: true)
        loadNextQuestion(after: introLength)
    }

    func stop() {
        upcoming?.cancel()
        for task in [loadingTask, feedbackTask, timerTask] { task?.cancel() }
    }

    // MARK: - Questions

    /// Move on, or try again if that failed.
    public func next() {
        guard !isLoading else { return }
        if phase == .reveal, game.isLastQuestion {
            finish()
        } else {
            loadNextQuestion()
        }
    }

    private func loadNextQuestion(after delay: Duration = .zero) {
        isLoading = true
        errorMessage = nil
        let prefetched = upcoming
        // Started right away, so that it loads during the delay.
        let attempt = prefetched ?? fetchNextQuestion()
        upcoming = attempt
        loadingTask = Task {
            defer { isLoading = false }
            do {
                try await Task.sleep(for: delay)
                var question = try? await attempt.value
                try Task.checkCancellation()
                // One that was loaded ahead gets a second chance before bothering the student.
                if question == nil { question = try await (prefetched == nil ? attempt : fetchNextQuestion()).value }
                try Task.checkCancellation()
                if let question {
                    upcoming = nil
                    ask(question)
                }
            } catch {
                guard !Task.isCancelled else { return }
                upcoming = nil
                errorMessage = error.localizedDescription
            }
        }
    }

    private func fetchNextQuestion() -> Task<QuizQuestion, Error> {
        let index = game.nextIndex
        return Task { [tutor, readingLevel, game] in
            try await tutor.quizQuestion(
                transcript: game.transcript(forQuestionAt: index),
                difficulty: QuizGame.difficulty(at: index),
                readingLevel: readingLevel,
                previousQuestions: game.askedQuestions)
        }
    }

    private func ask(_ question: QuizQuestion) {
        feedbackTask?.cancel()
        game.ask(question)
        phase = .question
        questionShownAt = Date()
        timerTask = Task {
            try? await Task.sleep(for: .seconds(QuizGame.timeLimit))
            guard !Task.isCancelled, let index = game.indexWhenTimeRunsOut else { return }
            answer(index)
        }

        // Without saying which one is right, so that the tutor can't give it away.
        let options = zip(QuizQuestion.letters, question.answers).map { "\($0). \($1.text)" }
        voiceTutor?.quizQuestionShown("""
            Question \(game.index + 1) of \(QuizGame.questionCount) (difficulty: \(question.difficulty.rawValue)):
            \(question.question)
            \(options.joined(separator: "\n"))
            """)
    }

    // MARK: - Answers

    public func answer(_ index: Int) {
        guard let question = game.question, let isCorrect = game.answer(index),
              let correct = question.answers.first(where: \.isCorrect)
        else { return }
        timerTask?.cancel()
        phase = .reveal
        let chosen = question.answers[index]
        let seconds = Date().timeIntervalSince(questionShownAt)

        voiceTutor?.answerGiven("""
            [STUDENT ANSWERED — Question \(game.index + 1)]
            Question: \(question.question)
            Student chose: \(chosen.text)
            \(isCorrect ? "That is CORRECT! 🎉" : "That is INCORRECT. The correct answer was: \(correct.text)")
            Response time: \(seconds.formatted(.number.precision(.fractionLength(1))))s
            """)
        if !game.isLastQuestion { upcoming = fetchNextQuestion() }

        let feedback = tutor.streamReaction(
            question: question.question, chosen: chosen, correct: correct, wasCorrect: isCorrect,
            streak: game.streak, responseTimeSeconds: seconds)
        feedbackTask = Task {
            do {
                for try await text in feedback where !Task.isCancelled { game.feedback += text }
            } catch {
                guard !Task.isCancelled, game.feedback.isEmpty else { return }
                game.feedback = isCorrect
                    ? "Correct — well done."
                    : "Not quite. The correct answer was: \(correct.text)."
            }
        }
    }

    private func finish() {
        feedbackTask?.cancel()
        masteryChange = onFinish(QuizRecord(score: game.score, total: QuizGame.questionCount))
        phase = .scorecard
        let streak = game.streak > 1 ? "\nThe student finished on a \(game.streak)-question streak." : ""
        voiceTutor?.quizFinished("""
            [QUIZ COMPLETE]
            The quiz is over. Final score: \(game.score) out of \(QuizGame.questionCount).\(streak)
            """)
    }

    // MARK: - Looking back

    public func goBack() { game.goBack() }
    public func goForward() { game.goForward() }
}
