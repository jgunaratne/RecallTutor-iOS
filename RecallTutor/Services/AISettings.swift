import Foundation
import Observation
import RecallTutorCore

/// The Gemini key everything AI runs on: the user's own, or one lent to App Review.
@MainActor @Observable
final class AISettings: GeminiAccess {
    /// What the user entered: a Gemini key, or a code for App Review. Kept in the Keychain.
    /// Empty if there isn't one.
    private(set) var entry = ""
    /// The key a review code stands for. Only ever in memory, and never shown.
    private var reviewKey: String?

    var usesReviewCode: Bool { ReviewAccess.isCode(entry) }

    var client: GeminiClient? {
        let key = usesReviewCode ? reviewKey ?? "" : entry
        return key.isEmpty ? nil : GeminiClient(apiKey: key)
    }

    init() {
        Self.removeOldSettings()
        #if DEBUG
        // For the simulator: launch with SIMCTL_CHILD_GEMINI_API_KEY=...
        if Keychain.load(.gemini) == nil,
           let key = ProcessInfo.processInfo.environment["GEMINI_API_KEY"], !key.isEmpty {
            Keychain.save(key, for: .gemini)
        }
        #endif
        entry = Keychain.load(.gemini) ?? ""
    }

    /// Start using a key or review code, once it's known to work.
    func use(_ text: String) async throws {
        // A pasted key often brings a space or line break with it.
        let entry = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let reviewKey = ReviewAccess.isCode(entry) ? try await ReviewAccess().key(for: entry) : nil
        try await GeminiClient(apiKey: reviewKey ?? entry).checkKey()
        try Task.checkCancellation()
        Keychain.save(entry, for: .gemini)
        self.reviewKey = reviewKey
        self.entry = entry
    }

    func remove() {
        Keychain.delete(.gemini)
        reviewKey = nil
        entry = ""
    }

    /// Check that the current key still works.
    func check() async throws {
        if usesReviewCode { try await fetchReviewKey() }
        try await client?.checkKey()
    }

    /// The review key isn't stored, so get it again each time the app opens.
    func restoreReviewKey() async {
        guard usesReviewCode, reviewKey == nil else { return }
        try? await fetchReviewKey()
    }

    private func fetchReviewKey() async throws {
        let code = entry
        let key = try await ReviewAccess().key(for: code)
        // Not if it was changed or removed while waiting.
        if entry == code { reviewKey = key }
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
