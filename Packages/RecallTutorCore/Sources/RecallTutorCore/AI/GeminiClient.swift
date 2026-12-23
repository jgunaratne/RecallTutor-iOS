import Foundation

/// Calls the Gemini API with the user's own key.
public struct GeminiClient: Sendable {
    static let base = URL(string: "https://generativelanguage.googleapis.com/v1beta")!

    let apiKey: String
    let session: URLSession

    public init(apiKey: String, session: URLSession = .shared) {
        self.apiKey = apiKey
        self.session = session
    }

    // MARK: - Text

    public func generate(_ request: GenerationRequest) async throws -> String {
        let data = try await send(
            "models/\(GeminiModel.text):generateContent", body: Self.body(for: request), timeout: 60)
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        let text = try reply.text()
        guard !text.isEmpty else { throw reply.reasonForSilence }
        return text
    }

    /// An answer that follows the request's schema.
    public func generate<Answer: Decodable>(_ request: GenerationRequest) async throws -> Answer {
        let text: String = try await generate(request)
        do {
            return try JSONDecoder().decode(Answer.self, from: Data(text.utf8))
        } catch {
            Log.error(.ai, "Couldn't read the answer: \(error)\n\(text.prefix(500))")
            throw AIError.unreadableAnswer
        }
    }

    /// The answer a few words at a time, as it's written.
    public func stream(_ request: GenerationRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await stream(request) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func stream(_ request: GenerationRequest, onText: (String) -> Void) async throws {
        let urlRequest = try makeRequest(
            "models/\(GeminiModel.text):streamGenerateContent", query: [URLQueryItem(name: "alt", value: "sse")],
            body: Self.body(for: request), timeout: 120)
        let (bytes, response) = try await session.bytes(for: urlRequest)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            var body = Data()
            for try await byte in bytes { body.append(byte) }
            throw Self.failure(status: status, body: body)
        }

        var hasText = false
        var last: Reply?
        for try await line in bytes.lines where line.hasPrefix("data:") {
            guard let reply = try? JSONDecoder().decode(Reply.self, from: Data(line.dropFirst(5).utf8)) else { continue }
            last = reply
            let text = try reply.text()
            guard !text.isEmpty else { continue }
            hasText = true
            onText(text)
        }
        try Task.checkCancellation()
        if !hasText { throw last?.reasonForSilence ?? AIError.emptyResponse }
    }

    /// Make one tiny request, so a bad key or missing credit shows up straight away
    /// instead of in the middle of a lecture.
    public func checkKey() async throws {
        let _: String = try await generate(GenerationRequest(prompt: "Reply with OK.", effort: .minimal))
    }

    static func body(for request: GenerationRequest) -> [String: Any] {
        var config: [String: Any] = [
            "thinkingConfig": ["thinkingLevel": request.effort.rawValue.uppercased()],
        ]
        if let schema = request.schema {
            config["responseMimeType"] = "application/json"
            config["responseJsonSchema"] = try? JSONSerialization.jsonObject(with: Data(schema.utf8))
        }
        var body: [String: Any] = [
            "contents": request.turns.map { ["role": $0.role.rawValue, "parts": [["text": $0.text]]] },
            "generationConfig": config,
        ]
        if let systemPrompt = request.systemPrompt {
            body["systemInstruction"] = ["parts": [["text": systemPrompt]]]
        }
        return body
    }

    // MARK: - Pictures, speech and video

    /// An illustration, as image file data.
    public func image(prompt: String, aspectRatio: String) async throws -> Data {
        let interaction = try await interact(timeout: 120, [
            "model": GeminiModel.image,
            "input": [["type": "text", "text": prompt]],
            "response_format": ["type": "image", "aspect_ratio": aspectRatio],
            "store": false,
        ])
        return try interaction.media("image")
    }

    /// `text` read aloud, as a WAV file.
    public func speech(_ text: String, voice: String, style: String) async throws -> Data {
        let interaction = try await interact(timeout: 300, [
            "model": GeminiModel.speech,
            "input": [[
                "type": "user_input",
                "content": [[
                    "type": "text", "text": text,
                    "annotations": [["type": "speech_metadata", "style": style]],
                ] as [String: Any]],
            ] as [String: Any]],
            "response_format": ["type": "audio", "mime_type": "audio/wav"],
            "generation_config": ["speech_config": [["voice": voice]]],
            "store": false,
        ])
        return try interaction.media("audio")
    }

    /// Start making a scene, and return an ID to ask for it with.
    ///
    /// It's made in the background on Google's side, so it survives the app being
    /// suspended for a while.
    public func startVideo(prompt: String, firstFrame: Data?, seconds: Int) async throws -> String {
        var input: [[String: Any]] = [["type": "text", "text": prompt]]
        if let firstFrame {
            input.insert(
                ["type": "image", "data": firstFrame.base64EncodedString(), "mime_type": "image/jpeg"], at: 0)
        }
        let interaction = try await interact(timeout: 60, [
            "model": GeminiModel.video,
            "input": input,
            "response_format": ["type": "video", "aspect_ratio": "9:16", "duration": "\(seconds)s"],
            "background": true,
        ])
        guard let id = interaction.id else { throw AIError.emptyResponse }
        return id
    }

    /// The finished scene as MP4 data, or `nil` while it's still being made.
    public func video(id: String) async throws -> Data? {
        let data = try await send("interactions/\(id)", body: nil, timeout: 120)
        let interaction = try JSONDecoder().decode(Interaction.self, from: data)
        switch interaction.status {
        case "in_progress", "queued":
            return nil
        case "completed":
            return try interaction.media("video")
        default:
            throw interaction.failure
        }
    }

    private func interact(timeout: TimeInterval, _ body: [String: Any]) async throws -> Interaction {
        let data = try await send("interactions", body: body, timeout: timeout)
        let interaction = try JSONDecoder().decode(Interaction.self, from: data)
        if interaction.status == "failed" { throw interaction.failure }
        return interaction
    }

    // MARK: - Requests

    /// A POST if there's a body, and a GET otherwise.
    private func send(_ path: String, body: [String: Any]?, timeout: TimeInterval) async throws -> Data {
        let request = try makeRequest(path, body: body, timeout: timeout)
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Self.failure(status: status, body: data) }
        return data
    }

    private func makeRequest(
        _ path: String, query: [URLQueryItem] = [], body: [String: Any]?, timeout: TimeInterval
    ) throws -> URLRequest {
        guard !apiKey.isEmpty else { throw AIError.missingAPIKey }
        // Appending the path as a string keeps the colon in "model:method".
        let url = URL(string: "\(Self.base)/\(path)")!
        var request = URLRequest(url: query.isEmpty ? url : url.appending(queryItems: query))
        // In a header rather than the URL, so the key can't end up in logged addresses.
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = timeout
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    /// Turn a Gemini API error into something the user can act on.
    static func failure(status: Int, body: Data) -> AIError {
        let message = (try? JSONDecoder().decode(Failure.self, from: body))?.error.message ?? ""
        Log.error(.ai, "Gemini API error (HTTP \(status)): \(message)")
        switch status {
        case 401,
             // A mistyped key comes back as a 400, not a 401.
             400 where message.localizedCaseInsensitiveContains("api key"):
            return .apiKey("Google didn't accept your Gemini key. Check it in Settings. A new key can take a minute to start working.")
        case 403:
            return .apiKey("Your Gemini key isn't allowed to do this. Create a new one at Google and add it in Settings.")
        case 429:
            return .apiKey(limitReached)
        default:
            return .provider(detail: unavailable)
        }
    }

    fileprivate static let limitReached =
        "Your Gemini key has reached its limit, or this needs billing turned on. Wait a while, or check usage and billing at Google."
    fileprivate static let unavailable = "Gemini isn't available right now. Try again in a moment."

    private struct Failure: Decodable {
        struct Detail: Decodable { var message: String? }
        var error: Detail
    }
}

/// An answer from `generateContent`, or one piece of a streamed one.
private struct Reply: Decodable {
    struct Candidate: Decodable {
        var content: Content?
        var finishReason: String?
    }
    struct Content: Decodable { var parts: [Part]? }
    struct Part: Decodable {
        var text: String?
        var thought: Bool?
    }
    struct Feedback: Decodable { var blockReason: String? }

    var candidates: [Candidate]?
    var promptFeedback: Feedback?

    private var isBlocked: Bool {
        promptFeedback?.blockReason != nil
            || ["SAFETY", "RECITATION", "PROHIBITED_CONTENT", "BLOCKLIST"]
                .contains(candidates?.first?.finishReason ?? "")
    }

    var reasonForSilence: AIError { isBlocked ? .blocked : .emptyResponse }

    /// Joins every part, because a thinking model can split its answer across several.
    func text() throws -> String {
        if isBlocked { throw AIError.blocked }
        return (candidates?.first?.content?.parts ?? [])
            .filter { $0.thought != true }
            .compactMap(\.text).joined()
    }
}

/// An answer from the Interactions API.
private struct Interaction: Decodable {
    struct Step: Decodable {
        var type: String?
        var content: [Block]?
    }
    struct Block: Decodable {
        var type: String?
        var data: String?
    }
    struct Problem: Decodable {
        var code: String?
        var message: String?

        enum CodingKeys: CodingKey { case code, message }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            // Sometimes a number.
            code = try? values.decode(String.self, forKey: .code)
            message = try? values.decode(String.self, forKey: .message)
        }
    }

    var id: String?
    var status: String?
    var steps: [Step]?
    var errors: [Problem]?

    /// The last image, audio or video the model made.
    func media(_ type: String) throws -> Data {
        let blocks = (steps ?? []).filter { $0.type == "model_output" }.flatMap { $0.content ?? [] }
        guard let encoded = blocks.last(where: { $0.type == type && $0.data != nil })?.data,
              let data = Data(base64Encoded: encoded), !data.isEmpty
        else { throw AIError.blocked }
        return data
    }

    var failure: AIError {
        let details = (errors ?? []).flatMap { [$0.code, $0.message] }.compactMap(\.self).joined(separator: " ")
        Log.error(.ai, "Interaction \(status ?? "without a status"): \(details)")
        func mentions(_ words: String...) -> Bool {
            words.contains { details.localizedCaseInsensitiveContains($0) }
        }
        if mentions("RESOURCE_EXHAUSTED", "quota", "rate limit", "rate_limit") {
            return .apiKey(GeminiClient.limitReached)
        }
        if mentions("safety", "policy", "policies", "blocked", "filtered", "prohibited") { return .blocked }
        return .provider(detail: GeminiClient.unavailable)
    }
}
