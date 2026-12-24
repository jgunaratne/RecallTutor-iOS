import Foundation
import Testing
@testable import RecallTutorCore

struct CardSplitterTests {
    private let paragraph = String(repeating: "Some words to read. ", count: 15)

    @Test func startsACardAtEveryHeading() {
        let cards = CardSplitter.splitIntoCards("## One\n\(paragraph)\n## Two\n\(paragraph)")
        #expect(cards.count == 2)
        #expect(cards[0].hasPrefix("## One") && cards[1].hasPrefix("## Two"))
    }

    @Test func keepsCodeTogether() {
        let code = "```\n" + String(repeating: "let a = 1\n\n## not a heading\n", count: 40) + "```"
        #expect(CardSplitter.splitIntoCards("## Code\n\(code)").count == 1)
    }

    /// The voice tutor reads finished cards while the rest is being written.
    @Test func doesNotChangeEarlierCardsAsMoreIsWritten() {
        let lecture = (1...4).map { "## Part \($0)\n\(paragraph)\n\n\(paragraph)" }.joined(separator: "\n\n")
        let final = CardSplitter.splitIntoCards(lecture)
        for length in stride(from: 0, to: lecture.count, by: 37) {
            let cards = CardSplitter.splitIntoCards(String(lecture.prefix(length)))
            let finished = Array(cards.dropLast())
            #expect(finished == Array(final.prefix(finished.count)))
        }
    }
}

struct IllustrationTests {
    @Test func picksTheLongestCards() {
        let cards = [100, 400, 200, 500, 300].map { String(repeating: "a", count: $0) }
        #expect(Illustration.cardIndices(in: cards) == [3, 1, 4])
        #expect(Illustration.cardIndices(in: [cards[1]]).isEmpty)
    }
}

struct LiveTutorPromptsTests {
    @Test(arguments: ReadingLevel.allCases)
    func hasACharacterForEveryTopic(level: ReadingLevel) {
        for topic in ["How do computers work?", "Fractions", "Inflation", "Ancient Rome", "DNA", "Gravity", "Chess"] {
            #expect(!LiveTutorPrompts.voice(topic: topic, level: level).isEmpty)
            #expect(LiveTutorPrompts.buildSystemInstruction(topic: topic, level: level).contains(topic))
        }
    }
}

struct PromptsTests {
    /// The simplest level is for adults who want plain language.
    @Test(arguments: ReadingLevel.allCases)
    func writesForAdultsAtEveryLevel(level: ReadingLevel) {
        for prompt in [
            Prompts.chatSystemPrompt(level: level),
            Prompts.quizGenerationSystemPrompt(difficulty: .warmup, level: level),
            Prompts.topicGenerationSystemPrompt(category: "Science", level: level),
            LiveTutorPrompts.buildSystemInstruction(topic: "Gravity", level: level),
        ] {
            #expect(prompt.contains("is an adult"))
            #expect(prompt.firstMatch(of: /(?i)\b(kids?|toys?|ages \d)/) == nil)
        }
        for category in TopicCategory.allCases {
            for topic in TopicCatalog.pick(category, level: level, count: 100) {
                #expect("\(topic.label) \(topic.prompt)".firstMatch(of: /(?i)\b(kids?|toys?|grown-ups|allowance)\b/) == nil)
            }
        }
    }
}
