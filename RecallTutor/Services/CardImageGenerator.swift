import Foundation
import Observation
import RecallTutorCore
import UIKit

/// Generates illustrative images for lecture cards. Manages an in-memory
/// cache so images survive card-swipe navigation within a single lecture
/// session.
///
/// Usage: create one instance per lecture, call `generateImages(for:)`
/// once streaming finishes, and query `images[cardIndex]` to render.
@Observable
@MainActor
final class CardImageGenerator {

    /// Generated images keyed by card index.
    private(set) var images: [Int: UIImage] = [:]

    /// Card indices currently being generated.
    private(set) var generating: Set<Int> = []

    /// Card indices that failed generation (won't auto-retry).
    private var failed: Set<Int> = []

    /// In-flight tasks so we can cancel on reset.
    private var tasks: [Int: Task<Void, Never>] = [:]

    // MARK: - Public

    /// Kick off image generation for eligible cards. Safe to call
    /// repeatedly — already-cached or in-flight indices are skipped.
    func generateImages(for cards: [String]) {
        guard AISettings.shared.hasKey else { return }
        let client = AISettings.shared.client
        let eligible = Self.imageIndices(for: cards)
        for index in eligible {
            guard images[index] == nil,
                  !generating.contains(index),
                  !failed.contains(index) else { continue }

            let content = cards[index]
            // A revisited lecture has its illustrations on disk already; a
            // paid round trip here would produce different art for the same
            // card, so the cache is checked before anything is billed.
            if let cached = CardImageCache.image(forCardContent: content) {
                images[index] = cached
                continue
            }

            generating.insert(index)
            tasks[index] = Task {
                defer {
                    generating.remove(index)
                    tasks.removeValue(forKey: index)
                }
                do {
                    let image = try await Self.generate(cardContent: content, client: client)
                    if !Task.isCancelled {
                        images[index] = image
                        CardImageCache.store(image, forCardContent: content)
                    }
                } catch {
                    if !Task.isCancelled {
                        Log.error(.ai, "No illustration: \(error.localizedDescription)")
                        failed.insert(index)
                    }
                }
            }
        }
    }

    /// Cancel all in-flight work and clear the cache.
    func reset() {
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        images.removeAll()
        generating.removeAll()
        failed.removeAll()
    }

    /// Pick which cards get illustrations: the 3 most text-heavy cards
    /// (minimum 150 chars). These are the cards that benefit most from
    /// a visual break to complement the dense content.
    static func imageIndices(for cards: [String]) -> Set<Int> {
        guard cards.count > 1 else { return [] }
        // Rank cards by character count, pick the top 3 that exceed
        // the minimum threshold.
        let ranked = cards.enumerated()
            .filter { $0.element.count > 150 }
            .sorted { $0.element.count > $1.element.count }
            .prefix(3)
        return Set(ranked.map(\.offset))
    }

    // MARK: - Making one

    private static func generate(cardContent: String, client: GeminiClient) async throws -> UIImage {
        let data = try await client.image(
            prompt: illustrationPrompt(for: cardContent), aspectRatio: aspectRatio)
        guard let image = UIImage(data: data) else { throw AIError.emptyResponse }
        return image
    }

    /// Landscape 3:2, close to the card illustration's display frame (see
    /// CardIllustrationView) so there's minimal letterboxing.
    static let aspectRatio = "3:2"

    /// Build a focused illustration prompt from the card text.
    private static func illustrationPrompt(for cardContent: String) -> String {
        """
        Create a simple, clean educational illustration that visually \
        represents the key concept described below. Use a flat design \
        style with soft, harmonious colors on a light background. Do not \
        include any text, labels, or words in the image. The illustration \
        should be conceptual and elegant:

        \(String(cardContent.prefix(600)))
        """
    }
}
