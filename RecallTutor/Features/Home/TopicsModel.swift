import Foundation
import Observation
import RecallTutorCore

/// The topics suggested on the home screen: from Gemini if there's a key, and otherwise
/// ones that come with the app.
@MainActor @Observable
final class TopicsModel {
    /// What the topics depend on. A change means finding new ones.
    struct Source: Equatable {
        var level: ReadingLevel
        var hasKey: Bool
    }

    private(set) var topics: TopicCache.Topics = [:]
    /// Sections that are getting more topics.
    private(set) var loadingMore: Set<TopicCategory> = []

    var isLoading: Bool { topics.isEmpty }
    var source: Source { Source(level: preferences.readingLevel, hasKey: AISettings.shared.hasKey) }

    private let preferences: StudyPreferences
    @ObservationIgnored private let cache = TopicCache()
    /// What `topics` are based on, once they're final.
    @ObservationIgnored private var loadedSource: Source?

    init(preferences: StudyPreferences) {
        self.preferences = preferences
        topics = cache.load(for: preferences.readingLevel)?.topics ?? [:]
    }

    func load() async {
        let source = source
        guard loadedSource != source else { return }

        // Recent ones are kept, so that opening the app doesn't use the key every time.
        let cached = cache.load(for: source.level)
        topics = cached?.topics ?? [:]
        if cached?.isFresh != true {
            await generate(for: source)
        }
        if !Task.isCancelled { loadedSource = source }
    }

    /// Replace all of them.
    func refresh() async {
        topics = [:]
        // SwiftUI cancels a refresh when the view changes, which emptying the topics does.
        await Task { await generate(for: source) }.value
    }

    private func generate(for source: Source) async {
        var found: TopicCache.Topics = [:]
        if source.hasKey {
            let tutor = AISettings.shared.tutor
            await withTaskGroup(of: (TopicCategory, [Topic]?).self) { group in
                for category in TopicCategory.allCases {
                    group.addTask {
                        (category, try? await tutor.topics(category: category, readingLevel: source.level))
                    }
                }
                for await (category, topics) in group { found[category] = topics }
            }
        }
        guard !Task.isCancelled, source == self.source else { return }

        let isFromGemini = !found.isEmpty
        // Older suggestions are better than none.
        if !isFromGemini, !topics.isEmpty { return }
        for category in TopicCategory.allCases where found[category] == nil {
            found[category] = TopicCatalog.pick(category, level: source.level)
        }
        topics = found
        if isFromGemini { cache.save(found, for: source.level) }
    }

    func loadMore(in category: TopicCategory) async {
        guard loadingMore.insert(category).inserted else { return }
        defer { loadingMore.remove(category) }

        let source = source
        let shown = Set((topics[category] ?? []).map(\.prompt))
        var more: [Topic] = []
        if source.hasKey {
            more = (try? await AISettings.shared.tutor.topics(
                category: category, readingLevel: source.level, excluding: shown)) ?? []
            more.removeAll { shown.contains($0.prompt) }
        }
        guard source == self.source else { return }

        if more.isEmpty { more = TopicCatalog.pick(category, level: source.level, excluding: shown) }
        if more.isEmpty {
            // All of them have been shown, so start again.
            topics[category] = TopicCatalog.pick(category, level: source.level)
        } else {
            topics[category, default: []] += more
        }
    }
}
