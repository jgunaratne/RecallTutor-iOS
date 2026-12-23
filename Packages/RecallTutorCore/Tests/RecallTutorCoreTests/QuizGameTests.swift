import Foundation
import Testing
@testable import RecallTutorCore

struct QuizGameTests {
    /// The second answer is the right one.
    private func question(_ text: String) -> QuizQuestion {
        QuizQuestion(
            conceptTested: "", misconception: "", question: text, hostIntro: "", difficulty: .solid,
            answers: (0..<4).map { QuizAnswer(text: "\($0)", isCorrect: $0 == 1, whyTempting: "") })
    }

    @Test func keepsScoreAndStreak() {
        var game = QuizGame(topic: "T", cards: ["A"])
        #expect(game.answer(0) == nil)
        for (index, choice) in [1, 1, 0, 1].enumerated() {
            #expect(game.nextIndex == index)
            game.ask(question("Q\(index)"))
            #expect(game.answer(choice) == (choice == 1))
            // Only the first answer counts.
            #expect(game.answer(1) == nil)
        }
        #expect(game.score == 3 && game.streak == 1)
        #expect(game.askedQuestions == ["Q0", "Q1", "Q2", "Q3"])
        #expect(!game.isLastQuestion)
        game.ask(question("Q4"))
        #expect(game.isLastQuestion)
        #expect(game.indexWhenTimeRunsOut == 0)
    }

    @Test func looksBackAtEarlierQuestions() {
        var game = QuizGame(topic: "T", cards: ["A"])
        #expect(!game.canGoBack)
        for name in ["Q0", "Q1", "Q2"] {
            game.ask(question(name))
            game.answer(1)
            game.feedback = "About \(name)"
        }
        game.goBack()
        #expect(game.reviewed?.question.question == "Q1" && game.reviewed?.feedback == "About Q1")
        game.goBack()
        #expect(game.reviewed?.question.question == "Q0" && !game.canGoBack)
        game.goForward()
        game.goForward()
        #expect(game.reviewed == nil && game.question?.question == "Q2")
    }

    @Test func asksAboutEachCardInTurn() {
        let game = QuizGame(topic: "T", cards: ["First", "Second"])
        #expect(game.transcript(forQuestionAt: 1).contains("card 2 of 2"))
        #expect(game.transcript(forQuestionAt: 2).hasSuffix("First"))
    }
}

struct MasteryTests {
    private func mastery(_ scores: Int...) -> TopicMastery {
        var conversation = Conversation(startingWith: "Why is the sky blue?")
        conversation.messages.append(ChatMessage(role: .assistant, content: "Because light scatters."))
        conversation.quizzes = scores.map { QuizRecord(score: $0, total: 5) }
        return Mastery.compute(for: conversation)
    }

    @Test func needsMoreThanOneGoodQuiz() {
        #expect(mastery().level == .learning)
        #expect(mastery(1).level == .learning)
        #expect(mastery(3).level == .developing)
        #expect(mastery(5).level == .proficient)
        #expect(mastery(5, 5).level == .mastered && mastery(5, 5).score == 1)
        #expect(mastery(5, 5, 3).level != .mastered)
    }

    @Test func noticesTheTrend() {
        #expect(mastery(1, 4).trend == .improving)
        #expect(mastery(4, 1).trend == .slipping)
        #expect(mastery(3).trend == nil)
    }
}
