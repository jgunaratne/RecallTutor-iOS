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
    func illustrate(_ cards: [String]) {
        for index in Illustration.cardIndices(in: cards) where attempted.insert(index).inserted {
            inProgress.insert(index)
            Task {
                // Not cancelled when the lecture closes: it's paid for, and kept for next time.
                images[index] = await image(for: cards[index])
                inProgress.remove(index)
            }
        }
    }

    private func image(for card: String) async -> UIImage? {
        if let saved = await IllustrationCache.image(for: card) { return saved }
        guard AISettings.shared.hasKey else { return nil }
        do {
            let data = try await AISettings.shared.client.image(
                prompt: Illustration.prompt(for: card), aspectRatio: Illustration.aspectRatio)
            return await IllustrationCache.save(data, for: card)
        } catch {
            Log.error(.ai, "No illustration: \(error.localizedDescription)")
            return nil
        }
    }
}
