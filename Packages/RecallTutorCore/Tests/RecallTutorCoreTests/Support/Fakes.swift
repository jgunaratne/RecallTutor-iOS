import Foundation
@testable import RecallTutorCore

@MainActor
final class FakeAccess: GeminiAccess {
    var client: GeminiClient?

    init(_ client: GeminiClient? = nil) { self.client = client }

    /// Gemini always gives this answer.
    convenience init(answering body: String, status: Int = 200, staysOpen: Bool = false) {
        self.init(GeminiClient(
            apiKey: "k", session: StubURLProtocol.session(status: status, body: body, staysOpen: staysOpen).session))
    }
}

/// A speaker and microphone that only keep track of what happened.
@MainActor
final class FakeAudio: VoiceAudio {
    var onMicrophone: (Data) -> Void = { _ in }
    var onPlaybackFinished: () -> Void = {}
    var onStopped: (String) -> Void = { _ in }

    private(set) var isRunning = false
    private(set) var isMicrophoneOpen = false
    /// Chunks played since the last flush.
    private(set) var played = 0
    private(set) var turns = 0

    func start() throws { isRunning = true }
    func stop() { isRunning = false }
    func requestMicrophone() async -> Bool { true }
    func openMicrophone() throws { isMicrophoneOpen = true }
    func closeMicrophone() { isMicrophoneOpen = false }
    func beginTurn() { turns += 1 }
    func play(_ speech: Data) { played += 1 }
    func completeTurn() { onPlaybackFinished() }
    func flush() { played = 0 }
}

/// What Gemini sends for `text`.
enum GeminiReply {
    static func whole(_ text: String) -> String { json(text) }
    static func streamed(_ text: String) -> String { "data: \(json(text))\n\n" }

    private static func json(_ text: String) -> String {
        let reply = ["candidates": [["content": ["parts": [["text": text]]]]]]
        return String(decoding: (try? JSONSerialization.data(withJSONObject: reply)) ?? Data(), as: UTF8.self)
    }
}
