import Foundation
import Testing
@testable import RecallTutorCore

@MainActor
struct LectureModelTests {
    private let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
    private static let lecture = "## Sound\n" + String(repeating: "It travels as a wave. ", count: 12)

    private func model(_ access: FakeAccess) throws -> LectureModel {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        return LectureModel(
            history: ConversationHistory(fileURL: url), preferences: StudyPreferences(defaults: defaults), access: access
        ) { topic, level in
            // Without a key it never connects.
            VoiceTutor(topic: topic, readingLevel: level, access: FakeAccess(), audio: FakeAudio())
        }
    }

    @Test func writesAndKeepsALecture() async throws {
        let model = try model(FakeAccess(answering: GeminiReply.streamed(Self.lecture)))
        model.open(topic: "Sound")
        #expect(model.isWriting && model.isOpen)
        try await wait(for: "the lecture") { !model.isWriting }
        #expect(model.cards.count == 1 && model.canTakeQuiz && model.errorMessage == nil)

        // Opening it again doesn't write another.
        model.close()
        #expect(!model.isOpen)
        model.open(topic: "Sound")
        #expect(!model.isWriting && model.cards.count == 1 && model.history.conversations.count == 1)
    }

    /// Half a lecture must not pass for a whole one.
    @Test func doesNotKeepHalfALecture() async throws {
        let access = FakeAccess(answering: GeminiReply.streamed(Self.lecture), staysOpen: true)
        let model = try model(access)
        model.open(topic: "Sound")
        try await wait(for: "the first card") { !model.cards.isEmpty }
        // It's still being written.
        #expect(model.finishedCards.isEmpty && !model.canTakeQuiz)
        model.close()
        try await Task.sleep(for: .milliseconds(50))
        #expect(!model.isOpen && model.history.conversations.map(\.hasLecture) == [false])

        // Opening the topic again finishes the same one.
        access.client = FakeAccess(answering: GeminiReply.streamed(Self.lecture)).client
        model.open(topic: "Sound")
        try await wait(for: "the lecture") { !model.isWriting }
        #expect(model.history.conversations.map(\.hasLecture) == [true])
    }

    @Test func canTryAgainAfterAnError() async throws {
        let access = FakeAccess(answering: "{}", status: 503)
        let model = try model(access)
        model.start("Sound")
        try await wait(for: "an error") { model.errorMessage != nil }
        #expect(model.isUnfinished && !model.isWriting)

        access.client = FakeAccess(answering: GeminiReply.streamed(Self.lecture)).client
        model.write()
        #expect(model.errorMessage == nil)
        try await wait(for: "the lecture") { !model.isWriting }
        #expect(model.cards.count == 1)
    }

    @Test func dismissingAnErrorGoesBack() async throws {
        let access = FakeAccess(answering: GeminiReply.streamed(Self.lecture))
        let model = try model(access)
        model.start("Sound")
        try await wait(for: "the lecture") { !model.isWriting }

        // To the lecture before, if there is one.
        access.client = FakeAccess(answering: "{}", status: 503).client
        model.goDeeper()
        #expect(model.cards.isEmpty)
        try await wait(for: "an error") { model.errorMessage != nil }
        model.dismissError()
        #expect(model.cards.count == 1 && model.canTakeQuiz)

        // And to the home screen otherwise, without leaving anything behind.
        model.start("Light")
        try await wait(for: "an error") { model.errorMessage != nil }
        model.dismissError()
        #expect(!model.isOpen && model.history.conversations.count == 1)
    }

    @Test func carriesOnOnceThereIsAKey() async throws {
        let access = FakeAccess()
        let model = try model(access)
        model.start("Sound")
        #expect(model.showsKeySetup && !model.isOpen && model.history.conversations.isEmpty)

        // Closed without adding one. A key that's added later must not start anything.
        model.keySetupClosed()
        access.client = FakeAccess(answering: GeminiReply.streamed(Self.lecture)).client
        model.keySetupClosed()
        #expect(!model.isOpen)

        let withKey = access.client
        access.client = nil
        model.start("Sound")
        access.client = withKey
        model.keySetupClosed()
        #expect(model.isWriting && model.topicPrompt == "Sound")
    }
}

@MainActor
struct QuizModelTests {
    private static let question = #"{"concept_tested":"c","misconception":"m","question":"Q?","host_intro":"h","difficulty":"solid","answers":[{"text":"a","is_correct":true,"why_tempting":"w"},{"text":"b","is_correct":false,"why_tempting":"w"},{"text":"c","is_correct":false,"why_tempting":"w"},{"text":"d","is_correct":false,"why_tempting":"w"}]}"#

    private func quiz(
        _ access: FakeAccess, onFinish: @escaping (QuizRecord) -> MasteryChange? = { _ in nil }
    ) throws -> QuizModel {
        QuizModel(
            game: QuizGame(topic: "T", cards: ["Card"]), readingLevel: .high, tutor: try #require(access.tutor),
            voiceTutor: nil, introLength: .zero, onFinish: onFinish)
    }

    @Test func runsFromStartToFinish() async throws {
        var result: QuizRecord?
        let quiz = try quiz(FakeAccess(answering: GeminiReply.whole(Self.question))) { result = $0; return nil }
        for index in 0..<QuizGame.questionCount {
            try await wait(for: "question \(index)") { quiz.phase == .question && quiz.game.index == index }
            let right = try #require(quiz.game.question?.answers.firstIndex { $0.isCorrect })
            quiz.answer(index == 0 ? (right + 1) % 4 : right)
            #expect(quiz.phase == .reveal)
            quiz.next()
        }
        #expect(quiz.phase == .scorecard && result?.score == 4 && result?.total == 5)
    }

    @Test func saysWhenAQuestionCannotBeLoaded() async throws {
        let quiz = try quiz(FakeAccess(answering: "{}", status: 503))
        try await wait(for: "an error") { quiz.errorMessage != nil }
        #expect(quiz.phase == .intro && !quiz.isLoading)
        // Trying again starts over, without skipping a question.
        quiz.next()
        #expect(quiz.isLoading && quiz.errorMessage == nil && quiz.game.nextIndex == 0)
        quiz.stop()
    }
}
