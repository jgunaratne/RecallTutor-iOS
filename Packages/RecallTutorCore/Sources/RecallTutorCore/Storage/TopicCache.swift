import Foundation

/// The last topics Gemini came up with, so the home screen has something right away and
/// opening the app doesn't use the student's key every time.
public struct TopicCache: Sendable {
    public typealias Topics = [TopicCategory: [Topic]]

    private struct Snapshot: Codable {
        var readingLevel: ReadingLevel
        var topics: [String: [Topic]]
        /// Missing in files from older versions.
        var savedAt: Date?
    }

    private static let lifetime: TimeInterval = 24 * 60 * 60

    private let url: URL

    public init(fileURL: URL = .documentsDirectory.appending(path: "recalltutor_topic_cache.json")) {
        url = fileURL
    }

    /// The topics for a reading level, and whether they're recent enough to keep.
    public func load(for level: ReadingLevel, now: Date = Date()) -> (topics: Topics, isFresh: Bool)? {
        guard let snapshot = JSONFile<Snapshot>(url: url).load(), snapshot.readingLevel == level else { return nil }
        let topics = Topics(uniqueKeysWithValues: snapshot.topics.compactMap { key, topics in
            TopicCategory(rawValue: key).map { ($0, topics) }
        })
        guard !topics.isEmpty else { return nil }
        let age = snapshot.savedAt.map(now.timeIntervalSince) ?? .infinity
        return (topics, age < Self.lifetime)
    }

    public func save(_ topics: Topics, for level: ReadingLevel, now: Date = Date()) {
        let named = Dictionary(uniqueKeysWithValues: topics.map { ($0.key.rawValue, $0.value) })
        JSONFile(url: url).save(Snapshot(readingLevel: level, topics: named, savedAt: now))
    }
}
