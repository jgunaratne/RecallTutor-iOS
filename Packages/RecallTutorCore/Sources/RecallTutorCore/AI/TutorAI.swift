import Foundation

/// The written side of the tutor: lectures, quizzes, topic ideas and video scripts.
public struct TutorAI: Sendable {
    let client: GeminiClient

    public init(client: GeminiClient) {
        self.client = client
    }

    // MARK: - Lectures

    public func streamLecture(messages: [ChatMessage], readingLevel: ReadingLevel) -> AsyncThrowingStream<String, Error> {
        client.stream(GenerationRequest(
            turns: messages.map { .init(role: $0.role == .assistant ? .model : .user, text: $0.content) },
            systemPrompt: Prompts.chatSystemPrompt(level: readingLevel)))
    }

    // MARK: - Quizzes

    private static let quizQuestionSchema = """
        {
          "type": "object",
          "properties": {
            "concept_tested": {"type": "string", "description": "The single claim from the explanation this question tests"},
            "misconception": {"type": "string", "description": "The specific plausible misconception this question targets"},
            "question": {"type": "string", "description": "Max 25 words. Tests understanding, not verbatim recall of phrasing."},
            "host_intro": {"type": "string", "description": "One-line setup for this question, max 15 words"},
            "difficulty": {"type": "string", "enum": ["warmup", "solid", "tricky"]},
            "answers": {
              "type": "array",
              "description": "Exactly 4 items. Exactly one has is_correct=true.",
              "minItems": 4,
              "maxItems": 4,
              "items": {
                "type": "object",
                "properties": {
                  "text": {"type": "string", "description": "Max 8 words"},
                  "is_correct": {"type": "boolean"},
                  "why_tempting": {"type": "string", "description": "Why a learner would pick this. For the correct answer: why it is right."}
                },
                "required": ["text", "is_correct", "why_tempting"]
              }
            }
          },
          "required": ["concept_tested", "misconception", "question", "host_intro", "difficulty", "answers"]
        }
        """

    public func quizQuestion(
        transcript: String,
        difficulty: QuizDifficulty,
        readingLevel: ReadingLevel,
        previousQuestions: [String]
    ) async throws -> QuizQuestion {
        var question: QuizQuestion = try await client.generate(GenerationRequest(
            prompt: Prompts.quizGenerationUserPrompt(transcript: transcript, previousQuestions: previousQuestions),
            systemPrompt: Prompts.quizGenerationSystemPrompt(difficulty: difficulty, level: readingLevel),
            schema: Self.quizQuestionSchema))
        guard question.isValid else { throw AIError.unreadableAnswer }
        question.answers.shuffle()
        return question
    }

    /// The student is waiting for this one, so it doesn't stop to think.
    public func streamReaction(
        question: String,
        chosen: QuizAnswer,
        correct: QuizAnswer,
        wasCorrect: Bool,
        streak: Int,
        responseTimeSeconds: Double
    ) -> AsyncThrowingStream<String, Error> {
        client.stream(GenerationRequest(
            prompt: Prompts.reactUserPrompt(
                question: question, chosen: chosen, correct: correct, wasCorrect: wasCorrect,
                streak: streak, responseTimeSeconds: responseTimeSeconds),
            systemPrompt: Prompts.reactionSystemPrompt,
            effort: .minimal))
    }

    // MARK: - Topics

    private static let topicsSchema = """
        {
          "type": "object",
          "properties": {
            "topics": {
              "type": "array",
              "description": "The topics.",
              "items": {
                "type": "object",
                "properties": {
                  "label": {"type": "string", "description": "Short label, max 3 words"},
                  "prompt": {"type": "string", "description": "The exact prompt/question to ask the tutor"}
                },
                "required": ["label", "prompt"]
              }
            }
          },
          "required": ["topics"]
        }
        """

    /// - Parameters:
    ///   - studied: What the student has had lectures on, most recent first.
    ///   - shown: Labels of topics that were suggested before.
    public func topics(
        category: TopicCategory, readingLevel: ReadingLevel, count: Int, studied: [String] = [], shown: [String] = []
    ) async throws -> [Topic] {
        struct Answer: Decodable { var topics: [Topic] }

        let answer: Answer = try await client.generate(GenerationRequest(
            prompt: Prompts.topicGenerationUserPrompt(count: count, studied: studied, shown: shown),
            systemPrompt: Prompts.topicGenerationSystemPrompt(category: category.rawValue, level: readingLevel),
            schema: Self.topicsSchema,
            effort: .minimal))
        return answer.topics
    }
}
