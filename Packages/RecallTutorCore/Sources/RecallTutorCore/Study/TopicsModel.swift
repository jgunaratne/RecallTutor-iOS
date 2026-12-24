import Foundation
import Observation

/// The topics suggested on the home screen. Every launch shows new ones: from Gemini if
/// there's a key, and otherwise ones that come with the app.
@MainActor @Observable
public final class TopicsModel {
    /// What the topics depend on. A change means showing others.
    public struct Source: Equatable, Sendable {
        var level: ReadingLevel
        var hasKey: Bool
    }

    /// How many topics a section starts with, and gets when asked for more.
    static let count = 5
    /// Enough for three launches, so that most of them don't need Gemini.
    static let batch = 15
    /// Coming back after this long is like opening the app again.
    private static let absence: TimeInterval = 60 * 60

    /// A section that's missing is still being loaded.
    public private(set) var topics: [TopicCategory: [Topic]] = [:]
    /// Sections that are getting more topics.
    public private(set) var loadingMore: Set<TopicCategory> = []

    public var source: Source { Source(level: preferences.readingLevel, hasKey: access.hasKey) }

    private let preferences: StudyPreferences
    private let access: any GeminiAccess
    private let history: ConversationHistory
    @ObservationIgnored private let file: JSONFile<TopicStock>
    @ObservationIgnored private var stock: TopicStock
    /// What `topics` are based on.
    @ObservationIgnored private var shownSource: Source?
    /// Some came with the app, because there was no key.
    @ObservationIgnored private var isBuiltIn = false
    @ObservationIgnored private var restocks: [TopicCategory: Task<Void, Never>] = [:]
    @ObservationIgnored private var leftAt: Date?

    public init(
        preferences: StudyPreferences, access: any GeminiAccess, history: ConversationHistory,
        fileURL: URL = .documentsDirectory.appending(path: "recalltutor_topics.json")
    ) {
        self.preferences = preferences
        self.access = access
        self.history = history
        file = JSONFile(url: fileURL)
        stock = file.load() ?? TopicStock(readingLevel: preferences.readingLevel)
        // From before version 2, which kept the same topics for a day.
        try? FileManager.default.removeItem(at: .documentsDirectory.appending(path: "recalltutor_topic_cache.json"))
    }

    // MARK: - Showing topics

    /// Show topics if there are none for this reading level and key.
    public func load() async {
        guard let shown = shownSource, shown.level == source.level else { return await showNew() }
        guard shown != source else { return }
        if isBuiltIn || topics.count < TopicCategory.allCases.count { return await showNew() }
        // Only the key has changed. App Review's arrives a moment after the topics are shown,
        // and there's no reason to replace those.
        shownSource = source
        prepareNextTime(in: TopicCategory.allCases)
    }

    /// Replace all of them with ones the student hasn't seen.
    public func showNew() async {
        let source = source
        if shownSource != source { cancelRestocks() }
        shownSource = source
        stock.use(source.level)

        var short: [TopicCategory] = []
        for category in TopicCategory.allCases {
            if stock.count(in: category) >= Self.count {
                topics[category] = stock.take(Self.count, from: category)
            } else {
                topics[category] = nil
                short.append(category)
            }
        }

        isBuiltIn = !short.isEmpty && !source.hasKey

        // Each section appears as soon as it's there.
        await withTaskGroup { group in
            for category in short {
                group.addTask { await self.fill(category, for: source) }
            }
        }
        guard source == self.source else { return }
        save()
        prepareNextTime(in: TopicCategory.allCases.filter { !short.contains($0) })
    }

    private func fill(_ category: TopicCategory, for source: Source) async {
        await restock(category)
        guard source == self.source, topics[category] == nil else { return }
        topics[category] = next(in: category)
    }

    public func loadMore(in category: TopicCategory) async {
        guard loadingMore.insert(category).inserted else { return }
        defer { loadingMore.remove(category) }

        let source = source
        if stock.count(in: category) < Self.count { await restock(category) }
        guard source == self.source, let shown = topics[category] else { return }
        let more = next(in: category).filter { !shown.contains($0) }
        // Empty once every topic that comes with the app is on screen, so start again.
        topics[category] = more.isEmpty ? TopicCatalog.pick(category, level: source.level) : shown + more
        save()
    }

    /// Five topics, preferably ones the student hasn't seen.
    private func next(in category: TopicCategory) -> [Topic] {
        let latest = stock.shown(in: category).suffix(Self.count)
        var next = stock.take(Self.count, from: category)
        guard next.count < Self.count else { return next }

        let seen = stock.shown(in: category).map(\.prompt) + history.conversations.compactMap(\.topicPrompt)
        var builtIn = pick(Self.count - next.count, in: category, excluding: seen)
        next += builtIn
        if next.count < Self.count {
            // They have seen nearly all that come with the app. Avoid the latest ones.
            let again = pick(Self.count - next.count, in: category, excluding: (latest + next).map(\.prompt))
            next += again
            builtIn += again
        }
        stock.remember(builtIn, in: category)
        return next
    }

    private func pick(_ count: Int, in category: TopicCategory, excluding: [String]) -> [Topic] {
        TopicCatalog.pick(category, level: preferences.readingLevel, count: count, excluding: Set(excluding))
    }

    // MARK: - Leaving and coming back

    public func appLeft(at date: Date = Date()) { leftAt = date }

    /// iOS often keeps the app open for days, and the student sees no difference between
    /// that and a launch.
    public func appReturned(at date: Date = Date()) async {
        guard let leftAt else { return }
        self.leftAt = nil
        guard shownSource != nil, date.timeIntervalSince(leftAt) >= Self.absence else { return }
        await showNew()
    }

    // MARK: - Getting them from Gemini

    /// Get topics for the next launch, while the student looks at these.
    private func prepareNextTime(in categories: [TopicCategory]) {
        for category in categories where stock.count(in: category) < Self.count {
            Task { await restock(category) }
        }
    }

    /// Does nothing without a key. If it fails, the next launch tries again.
    private func restock(_ category: TopicCategory) async {
        if let running = restocks[category] { return await running.value }
        guard let tutor = access.tutor else { return }

        let level = preferences.readingLevel
        let studied = history.conversations.prefix(20).map(\.title)
        let shown = stock.shown(in: category).map(\.label)
        let task = Task {
            let found = try? await tutor.topics(
                category: category, readingLevel: level, count: Self.batch, studied: studied, shown: shown)
            // The reading level or the key has changed, and with it what's being loaded.
            guard !Task.isCancelled else { return }
            restocks[category] = nil
            let prompts = Set(history.conversations.compactMap(\.topicPrompt))
            stock.add((found ?? []).filter { !prompts.contains($0.prompt) }, to: category)
            save()
        }
        restocks[category] = task
        await task.value
    }

    private func cancelRestocks() {
        for task in restocks.values { task.cancel() }
        restocks = [:]
    }

    private func save() { file.save(stock) }
}
