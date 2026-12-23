import Foundation
import RecallTutorCore

/// The written side of the tutor: lectures, quizzes and topic ideas.
struct TutorAI: Sendable {
    let client: GeminiClient

    // MARK: - Lectures

    func streamLecture(messages: [ChatMessage], readingLevel: ReadingLevel) -> AsyncThrowingStream<String, Error> {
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

    func quizQuestion(
        transcript: String,
        difficulty: QuizDifficulty,
        readingLevel: ReadingLevel,
        previousQuestions: [String]
    ) async throws -> QuizQuestion {
        let text = try await client.generate(GenerationRequest(
            prompt: Prompts.quizGenerationUserPrompt(transcript: transcript, previousQuestions: previousQuestions),
            systemPrompt: Prompts.quizGenerationSystemPrompt(difficulty: difficulty, level: readingLevel),
            schema: Self.quizQuestionSchema))
        var question = try JSONDecoder().decode(QuizQuestion.self, from: Data(text.utf8)).validated()
        question.answers.shuffle()
        return question
    }

    /// The student is waiting for this one, so it doesn't stop to think.
    func streamReaction(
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
            systemPrompt: Prompts.professorSystemPrompt,
            effort: .minimal))
    }

    // MARK: - Topics

    private static let topicsSchema = """
        {
          "type": "object",
          "properties": {
            "topics": {
              "type": "array",
              "description": "A list of 5 topics generated for the user.",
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

    func topics(category: String, readingLevel: ReadingLevel, excluding: Set<String>) async throws -> [Topic] {
        struct Answer: Decodable { var topics: [Topic] }

        let text = try await client.generate(GenerationRequest(
            prompt: Prompts.topicGenerationUserPrompt(excluding: excluding),
            systemPrompt: Prompts.topicGenerationSystemPrompt(category: category, level: readingLevel),
            schema: Self.topicsSchema,
            effort: .minimal))
        return try JSONDecoder().decode(Answer.self, from: Data(text.utf8)).topics
    }
}
