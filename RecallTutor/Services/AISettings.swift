import Foundation
import Observation
import RecallTutorCore

/// The user's own Gemini key, which everything AI runs on.
@MainActor @Observable
final class AISettings {
    static let shared = AISettings()

    /// Kept in the Keychain. Empty if there isn't one.
    private(set) var geminiKey = ""

    var hasKey: Bool { !geminiKey.isEmpty }

    private init() {
        Self.removeOldSettings()
        #if DEBUG
        // For the simulator: launch with SIMCTL_CHILD_GEMINI_API_KEY=...
        if Keychain.load(.gemini) == nil,
           let key = ProcessInfo.processInfo.environment["GEMINI_API_KEY"], !key.isEmpty {
            Keychain.save(key, for: .gemini)
        }
        #endif
        geminiKey = Keychain.load(.gemini) ?? ""
    }

    var client: GeminiClient { GeminiClient(apiKey: geminiKey) }

    /// Lectures, quizzes, topics and video scripts.
    var tutor: TutorAI { TutorAI(client: client) }

    /// Start using a key, once it's known to work.
    func use(_ text: String) async throws {
        // A pasted key often brings a space or line break with it.
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        try await GeminiClient(apiKey: key).checkKey()
        try Task.checkCancellation()
        Keychain.save(key, for: .gemini)
        geminiKey = key
    }

    func remove() {
        Keychain.delete(.gemini)
        geminiKey = ""
    }

    /// Check that the current key still works.
    func check() async throws {
        try await client.checkKey()
    }

    /// Earlier versions also supported Claude and OpenAI, and had accounts and a
    /// subscription. Don't leave those keys and settings behind.
    private static func removeOldSettings() {
        Keychain.delete(.anthropic)
        Keychain.delete(.openai)
        for key in [
            "recalltutor_provider", "recalltutor_used_free_lecture_ids",
            "recalltutor_manual_pro_override", "recalltutor_skipped_sign_in",
        ] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
