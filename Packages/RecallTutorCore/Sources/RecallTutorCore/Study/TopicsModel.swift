import Foundation
import Observation

/// The topics suggested on the home screen: from Gemini if there's a key, and otherwise
/// ones that come with the app.
@MainActor @Observable
public final class TopicsModel {
    /// What the topics depend on. A change means finding new ones.
    public struct Source: Equatable, Sendable {
        var level: ReadingLevel
        var hasKey: Bool
    }

    public private(set) var topics: TopicCache.Topics = [:]
    /// Sections that are getting more topics.
    public private(set) var loadingMore: Set<TopicCategory> = []

    public var isLoading: Bool { topics.isEmpty }
    public var source: Source { Source(level: preferences.readingLevel, hasKey: access.hasKey) }

    private let preferences: StudyPreferences
    private let access: any GeminiAccess
    @ObservationIgnored private let cache: TopicCache
    /// What `topics` are based on, once they're final.
    @ObservationIgnored private var loadedSource: Source?

    public init(preferences: StudyPreferences, access: any GeminiAccess, cache: TopicCache = TopicCache()) {
        self.preferences = preferences
        self.access = access
        self.cache = cache
        topics = cache.load(for: preferences.readingLevel)?.topics ?? [:]
    }

    public func load() async {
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
    public func refresh() async {
        topics = [:]
        // SwiftUI cancels a refresh when the view changes, which emptying the topics does.
        await Task { await generate(for: source) }.value
    }

    private func generate(for source: Source) async {
        var found: TopicCache.Topics = [:]
        if let tutor = access.tutor {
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

    public func loadMore(in category: TopicCategory) async {
        guard loadingMore.insert(category).inserted else { return }
        defer { loadingMore.remove(category) }

        let source = source
        let shown = Set((topics[category] ?? []).map(\.prompt))
        var more: [Topic] = []
        if let tutor = access.tutor {
            more = (try? await tutor.topics(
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
