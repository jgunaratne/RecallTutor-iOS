import Foundation
import Testing
@testable import RecallTutorCore

@MainActor
struct TopicsModelTests {
    private let folder = URL.temporaryDirectory
    private let id = UUID().uuidString
    private let preferences: StudyPreferences
    private let history: ConversationHistory

    init() throws {
        preferences = StudyPreferences(defaults: try #require(UserDefaults(suiteName: id)))
        history = ConversationHistory(fileURL: folder.appending(path: "\(id)-history.json"))
    }

    /// The app being opened, with what it saved the last time.
    private func launch(_ access: FakeAccess) async -> TopicsModel {
        let model = TopicsModel(
            preferences: preferences, access: access, history: history, fileURL: folder.appending(path: "\(id)-topics.json"))
        await model.load()
        return model
    }

    /// Gemini always gives these.
    private func gemini(_ numbers: ClosedRange<Int>) -> FakeAccess {
        let topics = numbers.map { #"{"label":"Topic \#($0)","prompt":"Tell me about \#($0)"}"# }
        return FakeAccess(answering: GeminiReply.whole(#"{"topics":[\#(topics.joined(separator: ","))]}"#))
    }

    private func labels(_ model: TopicsModel) -> [String] { (model.topics[.science] ?? []).map(\.label) }

    @Test func showsNewTopicsAtEveryLaunch() async {
        let access = gemini(1...15)
        #expect(labels(await launch(access)) == (1...5).map { "Topic \($0)" })
        // No connection needed for the next two.
        access.client = nil
        #expect(labels(await launch(access)) == (6...10).map { "Topic \($0)" })
        #expect(labels(await launch(access)) == (11...15).map { "Topic \($0)" })
        // And then the ones that come with the app.
        let builtIn = labels(await launch(access))
        #expect(builtIn.count == 5 && !builtIn.contains { $0.hasPrefix("Topic") })
    }

    @Test func getsMoreBeforeTheyRunOut() async throws {
        let access = gemini(1...10)
        _ = await launch(access)
        access.client = gemini(11...20).client
        let second = await launch(access)
        #expect(labels(second) == (6...10).map { "Topic \($0)" })
        // While the student looks at the last ones, new ones arrive for the next launch.
        let file = folder.appending(path: "\(id)-topics.json")
        try await wait(for: "new topics") { (try? String(contentsOf: file, encoding: .utf8))?.contains("Topic 20") == true }
        access.client = nil
        #expect(labels(await launch(access)) == (11...15).map { "Topic \($0)" })
    }

    @Test func leavesOutWhatTheStudentKnows() async {
        _ = history.start(with: "Tell me about 2")
        #expect(labels(await launch(gemini(1...15))) == [1, 3, 4, 5, 6].map { "Topic \($0)" })
        // The same answer again has nothing new in it.
        var seen: Set<String> = []
        for _ in 0..<4 {
            let now = labels(await launch(gemini(1...15)))
            #expect(now.count == 5 && seen.isDisjoint(with: now))
            seen.formUnion(now)
        }
    }

    @Test func worksWithoutAKey() async {
        // More launches than there are topics.
        var last: [String] = []
        for _ in 0..<8 {
            let model = await launch(FakeAccess())
            #expect(TopicCategory.allCases.allSatisfy { Set(model.topics[$0] ?? []).count == 5 })
            let now = labels(model)
            #expect(Set(now).isDisjoint(with: last))
            last = now
        }
    }

    /// Like the one lent to App Review.
    @Test func keepsTopicsWhenTheKeyArrivesLate() async {
        let access = gemini(1...15)
        _ = await launch(access)
        let client = access.client
        access.client = nil
        let model = await launch(access)
        access.client = client
        await model.load()
        #expect(labels(model) == (6...10).map { "Topic \($0)" })
    }

    @Test func replacesBuiltInTopicsOnceThereIsAKey() async {
        let access = FakeAccess()
        let model = await launch(access)
        access.client = gemini(1...15).client
        await model.load()
        #expect(labels(model) == (1...5).map { "Topic \($0)" })
    }

    @Test func fillsUpWhenGeminiFails() async {
        let model = await launch(FakeAccess(answering: "{}", status: 503))
        #expect(TopicCategory.allCases.allSatisfy { model.topics[$0]?.count == 5 })
    }

    @Test func comingBackLaterIsLikeALaunch() async {
        let model = await launch(gemini(1...15))
        let start = Date()
        model.appLeft(at: start)
        await model.appReturned(at: start.addingTimeInterval(10 * 60))
        #expect(labels(model).first == "Topic 1")
        model.appLeft(at: start)
        await model.appReturned(at: start.addingTimeInterval(2 * 60 * 60))
        #expect(labels(model).first == "Topic 6")
    }

    @Test func startsOverForAnotherReadingLevel() async {
        let access = gemini(1...15)
        let model = await launch(access)
        preferences.readingLevel = preferences.readingLevel == .high ? .middle : .high
        access.client = gemini(21...35).client
        await model.load()
        #expect(labels(model).first == "Topic 21")
    }

    @Test func addsMoreToASection() async {
        let model = await launch(gemini(1...15))
        await model.loadMore(in: .science)
        #expect(labels(model) == (1...10).map { "Topic \($0)" })
        #expect(model.topics[.humanities]?.count == 5)
    }
}
