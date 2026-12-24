import Foundation
import Testing
@testable import RecallTutorCore

struct TutorAITests {
    /// A tutor whose model always gives this answer.
    private func tutor(answering answer: String) throws -> TutorAI {
        let reply: [String: Any] = ["candidates": [["content": ["parts": [["text": answer]]]]]]
        let body = String(decoding: try JSONSerialization.data(withJSONObject: reply), as: UTF8.self)
        return TutorAI(client: GeminiClient(apiKey: "k", session: StubURLProtocol.session(body: body).session))
    }

    private func quiz(correct: [Bool]) -> String {
        let answers = correct.map { #"{"text":"a","is_correct":\#($0),"why_tempting":"w"}"# }.joined(separator: ",")
        return #"{"concept_tested":"c","misconception":"m","question":"Q?","host_intro":"h","difficulty":"solid","answers":[\#(answers)]}"#
    }

    private func ask(_ tutor: TutorAI) async throws -> QuizQuestion {
        try await tutor.quizQuestion(transcript: "T", difficulty: .solid, readingLevel: .high, previousQuestions: [])
    }

    @Test func onlyAsksQuestionsThatWork() async throws {
        #expect(try await ask(tutor(answering: quiz(correct: [false, true, false, false]))).question == "Q?")
        for bad in [quiz(correct: [true, true, false, false]), quiz(correct: [true, false]), "no idea"] {
            let tutor = try tutor(answering: bad)
            await #expect(throws: AIError.unreadableAnswer) { try await ask(tutor) }
        }
    }

    @Test func comesUpWithTopics() async throws {
        let tutor = try tutor(answering: #"{"topics":[{"label":"Sky","prompt":"Why?"}]}"#)
        #expect(try await tutor.topics(category: .science, readingLevel: .high, count: 1) == [Topic(label: "Sky", prompt: "Why?")])
    }

    @Test func writesVideoScripts() async throws {
        let tutor = try tutor(answering: #"{"narrationScript":"Once","scenes":[{"prompt":"Waves"}]}"#)
        let script = try await tutor.videoScript(for: ["Card"], length: .thirtySeconds)
        #expect(script.narration == "Once" && script.scenePrompts == ["Waves"])
        #expect(VideoLength.allCases.map(\.sceneCount) == [3, 6, 18])
    }
}
