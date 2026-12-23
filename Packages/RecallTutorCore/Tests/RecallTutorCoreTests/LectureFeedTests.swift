import Testing
@testable import RecallTutorCore

struct LectureFeedTests {
    @Test func introducesTheTopicOnceThenFollowsTheStudent() {
        var feed = LectureFeed()
        feed.update(cards: ["A"], current: 0)
        let prompt1 = feed.takePrompt()
        #expect(prompt1?.contains("[FIRST CARD]\nA") == true)

        // More cards arrive while the first is being read.
        feed.update(cards: ["A", "B"], current: 0)
        let result5 = feed.takePrompt()
        #expect(result5 == nil)

        feed.update(cards: ["A", "B"], current: 1)
        let prompt2 = feed.takePrompt()
        #expect(prompt2?.contains("just flipped") == true)
        feed.update(cards: ["A", "B"], current: 0)
        let prompt3 = feed.takePrompt()
        #expect(prompt3?.contains("flipped back") == true)
    }

    @Test func waitsForTheCardToBeFinished() {
        var feed = LectureFeed()
        feed.update(cards: [], current: 0)
        let prompt = feed.takePrompt(), context = feed.takeContext()
        #expect(prompt == nil && context == nil)
    }

    @Test func sendsEachCardOnce() {
        var feed = LectureFeed()
        feed.update(cards: ["A", "B"], current: 0)
        _ = feed.takePrompt()
        let result6 = feed.takeContext()
        #expect(result6 == "[CARD 2 CONTENT]\nB")
        let result7 = feed.takeContext()
        #expect(result7 == nil)

        feed.update(cards: ["A", "B", "C"], current: 0)
        let result8 = feed.takeContext()
        #expect(result8 == "[CARD 3 CONTENT]\nC")
    }

    @Test func sendsEverythingAgainToAServerThatForgot() {
        var feed = LectureFeed()
        feed.update(cards: ["A", "B"], current: 0)
        let result9 = feed.resumePrompt(because: "")
        #expect(result9 == nil)
        _ = feed.takePrompt()
        _ = feed.takeContext()
        feed.startOver()
        let prompt4 = feed.resumePrompt(because: "Back again.")
        #expect(prompt4?.contains("Back again. Pick up") == true)
        let result10 = feed.takeContext()
        #expect(result10 == "[CARD 2 CONTENT]\nB")
        let result11 = feed.takePrompt()
        #expect(result11 == nil)
    }
}
