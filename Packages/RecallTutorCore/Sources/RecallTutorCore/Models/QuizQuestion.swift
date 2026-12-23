public struct QuizAnswer: Codable, Equatable, Sendable {
    public var text: String
    public var isCorrect: Bool
    public var whyTempting: String

    private enum CodingKeys: String, CodingKey {
        case text
        case isCorrect = "is_correct"
        case whyTempting = "why_tempting"
    }
}

public enum QuizDifficulty: String, Codable, Sendable {
    case warmup, solid, tricky

    public var label: String {
        switch self {
        case .warmup: "Warm-up"
        case .solid: "Solid"
        case .tricky: "Tricky"
        }
    }
}

public struct QuizQuestion: Codable, Equatable, Sendable {
    public static let answerCount = 4
    public static let letters = ["A", "B", "C", "D"]

    public var conceptTested: String
    public var misconception: String
    public var question: String
    public var hostIntro: String
    public var difficulty: QuizDifficulty
    public var answers: [QuizAnswer]

    private enum CodingKeys: String, CodingKey {
        case conceptTested = "concept_tested"
        case misconception, question
        case hostIntro = "host_intro"
        case difficulty, answers
    }

    /// Whether it can be asked: four answers, one of them right.
    var isValid: Bool {
        answers.count == Self.answerCount && answers.count(where: \.isCorrect) == 1
    }
}
