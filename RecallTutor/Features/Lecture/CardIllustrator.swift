import Observation
import RecallTutorCore
import UIKit

/// Makes the pictures for the cards of a lecture.
@MainActor @Observable
final class CardIllustrator {
    /// By the position of the card.
    private(set) var images: [Int: UIImage] = [:]
    private(set) var inProgress: Set<Int> = []

    /// Cards that have been dealt with, including ones without a picture.
    @ObservationIgnored private var attempted: Set<Int> = []

    /// Does nothing for cards it has been asked about before.
    /// - Parameter client: Without one, only pictures that were made earlier are shown.
    func illustrate(_ cards: [String], client: GeminiClient?) {
        for index in Illustration.cardIndices(in: cards) where attempted.insert(index).inserted {
            inProgress.insert(index)
            Task {
                // Not cancelled when the lecture closes: it's paid for, and kept for next time.
                images[index] = await image(for: cards[index], client: client)
                inProgress.remove(index)
            }
        }
    }

    private func image(for card: String, client: GeminiClient?) async -> UIImage? {
        if let saved = await IllustrationCache.image(for: card) { return saved }
        guard let client else { return nil }
        do {
            let data = try await client.image(
                prompt: Illustration.prompt(for: card), aspectRatio: Illustration.aspectRatio)
            return await IllustrationCache.save(data, for: card)
        } catch {
            Log.error(.ai, "No illustration: \(error.localizedDescription)")
            return nil
        }
    }
}
