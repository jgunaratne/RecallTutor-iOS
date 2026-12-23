import Foundation

/// Builds the messages Recall Tutor sends over the Gemini Live WebSocket.
enum LiveRequest {
    /// The first message on every socket.
    ///
    /// There's no thinking level on purpose: that selects the model's fast mode.
    static func setup(
        model: String, voice: String, systemInstruction: String, resumptionHandle: String?
    ) -> String {
        return json(["setup": [
            "model": "models/\(model)",
            "generationConfig": [
                "responseModalities": ["AUDIO"],
                "speechConfig": ["voiceConfig": ["prebuiltVoiceConfig": ["voiceName": voice]]],
            ] as [String: Any],
            // Without compression an audio session ends after 15 minutes.
            "contextWindowCompression": ["slidingWindow": [String: String]()],
            // An empty config asks the server to start sending handles.
            "sessionResumption": resumptionHandle.map { ["handle": $0] } ?? [:],
            "systemInstruction": ["parts": [["text": systemInstruction]]],
            "realtimeInputConfig": [
                "automaticActivityDetection": [
                    // So that background noise doesn't interrupt the model.
                    "startOfSpeechSensitivity": "START_SENSITIVITY_LOW",
                    // Keeps the first syllable.
                    "prefixPaddingMs": 200,
                    // Google recommends 500 to 800. Less cuts people off when they pause.
                    "silenceDurationMs": 650,
                ] as [String: Any],
            ],
        ] as [String: Any]])
    }

    /// Microphone audio: base64 16 kHz mono 16-bit PCM.
    static func audio(base64: String) -> String {
        json(["realtimeInput": ["audio": ["data": base64, "mimeType": "audio/pcm;rate=16000"]]])
    }

    /// There's no more microphone audio for now.
    static var audioEnd: String { json(["realtimeInput": ["audioStreamEnd": true]]) }

    /// Text from the user. With `expectsReply` off, the model reads it but stays quiet.
    static func text(_ text: String, expectsReply: Bool) -> String {
        json(["clientContent": [
            "turns": [["role": "user", "parts": [["text": text]]] as [String: Any]],
            "turnComplete": expectsReply,
        ] as [String: Any]])
    }

    private static func json(_ object: [String: Any]) -> String {
        // Only strings, numbers and booleans go in, so encoding can't fail.
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}

/// Something the server told us.
enum LiveEvent: Equatable {
    case ready
    /// The server is about to close this socket and expects us to reconnect.
    case goAway
    /// A handle for carrying on this conversation on another socket.
    case resumable(handle: String)
    case audio(Data)
    case turnComplete
    /// The user started speaking over the model.
    case interrupted

    /// One message can hold several events.
    static func parse(_ data: Data) -> [LiveEvent] {
        guard let message = try? JSONDecoder().decode(ServerMessage.self, from: data) else { return [] }
        if message.goAway != nil { return [.goAway] }
        if let update = message.sessionResumptionUpdate {
            guard update.resumable == true, let handle = update.newHandle, !handle.isEmpty else { return [] }
            return [.resumable(handle: handle)]
        }
        if message.setupComplete != nil { return [.ready] }

        var events: [LiveEvent] = []
        for part in message.serverContent?.modelTurn?.parts ?? [] {
            // A turn can start with a few silent bytes, which aren't speech yet.
            if let inline = part.inlineData, inline.mimeType.hasPrefix("audio/"),
               let audio = Data(base64Encoded: inline.data), audio.count > 4 {
                events.append(.audio(audio))
            }
        }
        if message.serverContent?.turnComplete == true { events.append(.turnComplete) }
        if message.serverContent?.interrupted == true { events.append(.interrupted) }
        return events
    }
}

private struct ServerMessage: Decodable {
    /// Only its presence matters.
    struct Marker: Decodable {}
    struct ResumptionUpdate: Decodable {
        var newHandle: String?
        var resumable: Bool?
    }
    struct Content: Decodable {
        var modelTurn: Turn?
        var turnComplete: Bool?
        var interrupted: Bool?
    }
    struct Turn: Decodable { var parts: [Part]? }
    struct Part: Decodable { var inlineData: InlineData? }
    struct InlineData: Decodable {
        var mimeType: String
        var data: String
    }

    var setupComplete: Marker?
    var goAway: Marker?
    var sessionResumptionUpdate: ResumptionUpdate?
    var serverContent: Content?
}
