import Foundation

/// The rules and the state of one quiz, without the waiting for questions.
public struct QuizGame: Sendable {
    /// A question that has been answered, to look back at.
    public struct Answered: Sendable {
        public let question: QuizQuestion
        public let chosenIndex: Int
        public var feedback: String
    }

    private static let difficulties: [QuizDifficulty] = [.warmup, .warmup, .solid, .solid, .tricky]
    public static let questionCount = difficulties.count
    public static let timeLimit: TimeInterval = 45

    public let topic: String
    private let cards: [String]

    /// The question being asked, and how it was answered.
    public private(set) var question: QuizQuestion?
    public private(set) var chosenIndex: Int?
    public var feedback = ""

    public private(set) var score = 0
    public private(set) var streak = 0
    /// Questions before the current one.
    public private(set) var answered: [Answered] = []
    /// Which of `answered` is on screen, if the student went back.
    public private(set) var reviewedIndex: Int?

    public init(topic: String, cards: [String]) {
        self.topic = topic
        self.cards = cards
    }

    // MARK: - Asking

    /// The position of the current question.
    public var index: Int { answered.count }
    public var isLastQuestion: Bool { index == Self.questionCount - 1 }

    /// The position of the next question to load.
    public var nextIndex: Int { question == nil ? 0 : index + 1 }

    public var askedQuestions: [String] {
        answered.map(\.question.question) + [question?.question].compactMap(\.self)
    }

    public static func difficulty(at index: Int) -> QuizDifficulty { difficulties[index] }

    /// The card a question is based on, so that the quiz covers what the cards taught.
    public func transcript(forQuestionAt index: Int) -> String {
        let cardIndex = cards.isEmpty ? 0 : index % cards.count
        return """
            Student asked: \(topic)

            Tutor's lecture notes (card \(cardIndex + 1) of \(cards.count)) — base the question ONLY on this content:
            \(cards.isEmpty ? "" : cards[cardIndex])
            """
    }

    /// Move on to a question. The current one becomes part of the history.
    public mutating func ask(_ next: QuizQuestion) {
        archiveCurrentQuestion()
        question = next
    }

    private mutating func archiveCurrentQuestion() {
        if let question, let chosenIndex {
            answered.append(Answered(question: question, chosenIndex: chosenIndex, feedback: feedback))
        }
        question = nil
        chosenIndex = nil
        feedback = ""
        reviewedIndex = nil
    }

    // MARK: - Answering

    /// - Returns: Whether it was right, or `nil` if there was nothing to answer.
    @discardableResult
    public mutating func answer(_ index: Int) -> Bool? {
        guard let question, chosenIndex == nil, question.answers.indices.contains(index) else { return nil }
        chosenIndex = index
        reviewedIndex = nil
        let isCorrect = question.answers[index].isCorrect
        score += isCorrect ? 1 : 0
        streak = isCorrect ? streak + 1 : 0
        return isCorrect
    }

    /// Running out of time counts as a wrong answer.
    public var indexWhenTimeRunsOut: Int? { question?.answers.firstIndex { !$0.isCorrect } }

    // MARK: - Looking back

    public var reviewed: Answered? { reviewedIndex.map { answered[$0] } }
    public var canGoBack: Bool { (reviewedIndex ?? answered.count) > 0 }

    public mutating func goBack() {
        guard canGoBack else { return }
        reviewedIndex = (reviewedIndex ?? answered.count) - 1
    }

    /// Going forward from the last answered question returns to the current one.
    public mutating func goForward() {
        guard let index = reviewedIndex else { return }
        reviewedIndex = index + 1 < answered.count ? index + 1 : nil
    }
}
