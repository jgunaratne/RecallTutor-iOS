import Foundation
import Testing
@testable import RecallTutorCore

@MainActor
struct StorageTests {
    private let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")

    @Test func remembersConversations() {
        let history = ConversationHistory(fileURL: url)
        let first = history.start(with: "First\nwith details"), second = history.start(with: "Second")
        history.update(first.id) { $0.messages.append(ChatMessage(role: .assistant, content: "Answer")) }

        let reopened = ConversationHistory(fileURL: url)
        #expect(reopened.conversations.map(\.id) == [first.id, second.id])
        #expect(reopened[first.id]?.title == "First")
        #expect(reopened.conversation(on: "Third") == nil)
        #expect(reopened.conversation(on: "Second")?.id == second.id)
        // A newer one without a lecture doesn't replace it.
        let interrupted = reopened.start(with: "First\nwith details")
        #expect(reopened.conversation(on: "First\nwith details")?.id == first.id)
        reopened.delete(interrupted.id)

        reopened.delete(first.id)
        #expect(ConversationHistory(fileURL: url).conversations.map(\.id) == [second.id])
    }

    @Test func knowsHowFarEachTopicGot() {
        let history = ConversationHistory(fileURL: url)
        let quizzed = history.start(with: "A")
        history.update(quizzed.id) { $0.quizzes.append(QuizRecord(score: 1, total: 5)) }
        // Written again since, without another quiz.
        _ = history.start(with: "A")
        _ = history.start(with: "B")
        #expect(history.topicStatus == ["A": .quizzed, "B": .started])
    }

    /// The format of the version in the App Store.
    @Test func readsHistoryFromOlderVersions() throws {
        try Data(#"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","title":"Sky","messages":[{"role":"user","content":"Why?"},{"role":"assistant","content":"Because."}],"quizzes":[{"score":3,"total":5,"takenAt":780000000}],"createdAt":780000000,"updatedAt":780000000.5}]"#.utf8).write(to: url)
        let conversation = try #require(ConversationHistory(fileURL: url).conversations.first)
        #expect(conversation.title == "Sky" && conversation.hasLecture && conversation.quizzes[0].score == 3)
    }

    /// Saving would otherwise wipe out everything the student has done.
    @Test func keepsACopyOfAFileItCannotRead() throws {
        try Data("not json".utf8).write(to: url)
        let history = ConversationHistory(fileURL: url)
        #expect(history.conversations.isEmpty)
        _ = history.start(with: "New")
        #expect(try String(contentsOf: url.appendingPathExtension("unreadable"), encoding: .utf8) == "not json")
    }

    @Test func keepsTopicsForADay() throws {
        let cache = TopicCache(fileURL: url)
        let now = Date()
        cache.save([.science: [Topic(label: "Sky", prompt: "Why?")]], for: .high, now: now)
        let saved = try #require(cache.load(for: .high, now: now.addingTimeInterval(3600)))
        #expect(saved.topics[.science]?.first?.label == "Sky" && saved.isFresh)
        #expect(cache.load(for: .high, now: now.addingTimeInterval(25 * 3600))?.isFresh == false)
        #expect(cache.load(for: .middle) == nil)
    }

    @Test func readsTopicsFromOlderVersions() throws {
        try Data(#"{"readingLevel":"high","topics":{"Science":[{"label":"Sky","prompt":"Why?"}]}}"#.utf8).write(to: url)
        #expect(TopicCache(fileURL: url).load(for: .high)?.isFresh == false)
    }
}

struct TopicCatalogTests {
    @Test func hasUniqueTopicsForEverySection() {
        for level in ReadingLevel.allCases {
            for category in TopicCategory.allCases {
                let all = TopicCatalog.pick(category, level: level, count: 100)
                #expect(all.count >= 10 && Set(all.map(\.prompt)).count == all.count)
                let first = Set(TopicCatalog.pick(category, level: level).map(\.prompt))
                #expect(first.count == 5)
                let more = TopicCatalog.pick(category, level: level, excluding: first)
                #expect(first.isDisjoint(with: more.map(\.prompt)))
            }
        }
    }
}
