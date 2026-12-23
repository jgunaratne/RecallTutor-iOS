import Foundation
import Testing
@testable import RecallTutorCore

struct GeminiClientTests {
    private func client(status: Int = 200, _ body: String) -> (GeminiClient, String) {
        let (session, id) = StubURLProtocol.session(status: status, body: body)
        return (GeminiClient(apiKey: "secret", session: session), id)
    }

    @Test func asksTheCurrentModel() async throws {
        let (client, id) = client(#"{"candidates":[{"content":{"parts":[{"text":"hmm","thought":true},{"text":"He"},{"text":"llo"}]}}]}"#)
        #expect(try await client.generate(GenerationRequest(prompt: "Hi")) == "Hello")
        let request = try #require(StubURLProtocol.request(id))
        #expect(request.url?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models/gemini-helium:generateContent")
        #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "secret")
    }

    @Test func streamsText() async throws {
        let (client, id) = client("""
            data: {"candidates":[{"content":{"parts":[{"text":"One "}]}}]}

            data: {"candidates":[{"content":{"parts":[{"text":"two"}]},"finishReason":"STOP"}]}

            """)
        var text = ""
        for try await piece in client.stream(GenerationRequest(prompt: "Count")) { text += piece }
        #expect(text == "One two")
        #expect(StubURLProtocol.request(id)?.url?.absoluteString.hasSuffix(":streamGenerateContent?alt=sse") == true)
    }

    @Test func reportsABlockedStream() async {
        let (client, _) = client(#"data: {"promptFeedback":{"blockReason":"SAFETY"}}"#)
        await #expect(throws: AIError.blocked) {
            for try await _ in client.stream(GenerationRequest(prompt: "?")) {}
        }
    }

    @Test func sendsASchemaAndHowHardToThink() throws {
        let body = GeminiClient.body(for: GenerationRequest(prompt: "Q", schema: #"{"type":"object"}"#, effort: .minimal))
        let config = try #require(body["generationConfig"] as? [String: Any])
        #expect(config["responseJsonSchema"] as? [String: String] == ["type": "object"])
        #expect(config["thinkingConfig"] as? [String: String] == ["thinkingLevel": "MINIMAL"])
    }

    @Test func explainsKeyProblems() {
        let badKey = Data(#"{"error":{"message":"API key not valid."}}"#.utf8)
        guard case .apiKey = GeminiClient.failure(status: 400, body: badKey) else {
            Issue.record("Expected a key problem")
            return
        }
        #expect(GeminiClient.failure(status: 503, body: Data()) == .provider(detail: "Gemini isn't available right now. Try again in a moment."))
    }

    @Test func needsAKey() async {
        await #expect(throws: AIError.missingAPIKey) { try await GeminiClient(apiKey: "").checkKey() }
    }

    @Test func readsAPicture() async throws {
        let (client, _) = client(#"{"id":"i","status":"completed","steps":[{"type":"user_input","content":[{"type":"image","data":"AAAA"}]},{"type":"model_output","content":[{"type":"text","text":"Here"},{"type":"image","data":"AQID"}]}]}"#)
        #expect(try await client.image(prompt: "A cell", aspectRatio: "3:2") == Data([1, 2, 3]))
    }

    @Test func waitsForAVideo() async throws {
        let (busy, id) = client(#"{"id":"v1_x","status":"in_progress"}"#)
        #expect(try await busy.startVideo(prompt: "Waves", firstFrame: nil, seconds: 10) == "v1_x")
        #expect(try await busy.video(id: "v1_x") == nil)
        #expect(StubURLProtocol.request(id)?.httpMethod == "GET")

        let (limited, _) = client(#"{"status":"failed","errors":[{"code":429,"message":"RESOURCE_EXHAUSTED"}]}"#)
        await #expect(throws: AIError.self) { try await limited.video(id: "v1_x") }
        let (blocked, _) = client(#"{"status":"completed","steps":[]}"#)
        await #expect(throws: AIError.blocked) { try await blocked.video(id: "v1_x") }
    }
}
