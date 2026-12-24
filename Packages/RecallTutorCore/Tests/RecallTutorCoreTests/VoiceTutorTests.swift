import Foundation
import Testing
@testable import RecallTutorCore

/// Runs the voice tutor against a WebSocket server on this machine.
@MainActor @Suite(.serialized)
struct VoiceTutorTests {
    private static let speech = #"{"serverContent":{"modelTurn":{"parts":[{"inlineData":{"mimeType":"audio/pcm","data":"AQIDBAUG"}}]}}}"#
    private static let turnComplete = #"{"serverContent":{"turnComplete":true}}"#
    private static let interrupted = #"{"serverContent":{"interrupted":true}}"#

    private let server: LiveServer
    private let audio = FakeAudio()

    init() throws { server = try LiveServer() }

    /// A tutor that has started talking about the first of two cards.
    private func talkingTutor() async throws -> VoiceTutor {
        var timing = LiveSession.Timing()
        timing.reconnectBase = .milliseconds(20)
        let tutor = VoiceTutor(
            topic: "Sound", readingLevel: .high, access: FakeAccess(GeminiClient(apiKey: "k")), audio: audio,
            connection: LiveSession(url: try await server.start(), timing: timing))
        tutor.connect()
        // The first card arrives before the connection is there.
        tutor.updateCards(["One"], current: 0)
        try await wait(for: "the introduction") { server.messages.contains { $0.contains("[FIRST CARD]") } }
        tutor.updateCards(["One", "Two"], current: 0)
        server.send(Self.speech)
        try await wait(for: "speech") { tutor.isSpeaking }
        return tutor
    }

    private func prompts(_ marker: String) -> Int { server.messages.count { $0.contains(marker) } }

    @Test func introducesTheLectureOnce() async throws {
        let tutor = try await talkingTutor()
        defer { tutor.disconnect(); server.stop() }
        server.send(Self.turnComplete)
        // The second card is only sent between turns.
        try await wait(for: "the second card") { prompts("[CARD 2 CONTENT]") == 1 }
        #expect(!tutor.isSpeaking && prompts("[FIRST CARD]") == 1 && audio.turns == 1)
    }

    @Test func leavesTheOldCardWhenTheStudentTurnsIt() async throws {
        let tutor = try await talkingTutor()
        defer { tutor.disconnect(); server.stop() }
        tutor.updateCards(["One", "Two"], current: 1)
        #expect(!tutor.isSpeaking && audio.played == 0)
        try await wait(for: "the next prompt") { prompts("just flipped") == 1 }

        // The rest of the first card, and then the second.
        server.send(Self.speech)
        server.send(Self.interrupted)
        server.send(Self.speech)
        try await wait(for: "the second card") { tutor.isSpeaking }
        #expect(audio.played == 1 && audio.turns == 2)
    }

    @Test func answersAQuestion() async throws {
        let tutor = try await talkingTutor()
        defer { tutor.disconnect(); server.stop() }
        tutor.toggleMic()
        try await wait(for: "the microphone") { tutor.isMicOpen }
        #expect(audio.isMicrophoneOpen && !tutor.isSpeaking && audio.played == 0)

        // Talked over, and then the answer.
        server.send(Self.speech)
        server.send(Self.interrupted)
        server.send(Self.speech)
        try await wait(for: "the answer") { tutor.isSpeaking }
        #expect(!tutor.isMicOpen && !audio.isMicrophoneOpen)
        try await wait(for: "the end of the question") { prompts("audioStreamEnd") == 1 }
    }

    @Test func repeatsWhatWasMissedWhileMuted() async throws {
        let tutor = try await talkingTutor()
        defer { tutor.disconnect(); server.stop() }
        tutor.isMuted = true
        #expect(!tutor.isSpeaking && audio.played == 0)
        tutor.isMuted = false
        try await wait(for: "another go") { prompts("has just unmuted") == 1 }

        // Nothing was missed this time.
        server.send(Self.interrupted)
        server.send(Self.turnComplete)
        try await Task.sleep(for: .milliseconds(50))
        tutor.isMuted = true
        tutor.isMuted = false
        try await Task.sleep(for: .milliseconds(50))
        #expect(prompts("has just unmuted") == 1)
    }

    @Test func carriesOnAfterADroppedConnection() async throws {
        let tutor = try await talkingTutor()
        defer { tutor.disconnect(); server.stop() }
        server.drop()
        try await wait(for: "a new connection") { server.setups.count == 2 && tutor.status == .connected }
        try await wait(for: "another go") { prompts("dropped for a moment") == 1 }
        #expect(prompts("[FIRST CARD]") == 1 && audio.isRunning)
    }

    @Test func keepsQuietBetweenTheLectureAndTheQuiz() async throws {
        let tutor = try await talkingTutor()
        defer { tutor.disconnect(); server.stop() }
        tutor.quizStateChanged(isActive: true)
        #expect(!tutor.isSpeaking)
        server.send(Self.turnComplete)
        server.send(Self.speech)
        try await Task.sleep(for: .milliseconds(50))
        #expect(!tutor.isSpeaking && audio.played == 0)

        tutor.quizQuestionShown("What is sound?")
        try await wait(for: "the question") { prompts("[QUIZ QUESTION]") == 1 }
        server.send(Self.interrupted)
        server.send(Self.speech)
        try await wait(for: "the question out loud") { tutor.isSpeaking }
    }

    @Test func stopsWhenSomethingElseNeedsTheAudio() async throws {
        let tutor = try await talkingTutor()
        defer { tutor.disconnect(); server.stop() }
        audio.onStopped("A call came in.")
        #expect(tutor.status == .error && tutor.errorMessage == "A call came in." && !audio.isRunning)
        // Reconnecting picks up from the same card.
        tutor.connect()
        try await wait(for: "another go") { prompts("Pick up from this card") == 1 }
    }
}
