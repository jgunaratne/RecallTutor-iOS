import Foundation

/// Topics that haven't been shown yet, so that every launch can start with new ones right
/// away, and the ones that have, so that they don't come back.
struct TopicStock: Codable {
    /// How many shown topics to remember in each section.
    static let memory = 60

    private var readingLevel: ReadingLevel
    private var waiting: [String: [Topic]] = [:]
    /// The most recent ones are last.
    private var shown: [String: [Topic]] = [:]

    init(readingLevel: ReadingLevel) {
        self.readingLevel = readingLevel
    }

    /// Topics are written for one reading level, so a change makes the waiting ones useless.
    mutating func use(_ level: ReadingLevel) {
        guard level != readingLevel else { return }
        readingLevel = level
        waiting = [:]
    }

    func count(in category: TopicCategory) -> Int { waiting[category.rawValue]?.count ?? 0 }
    func shown(in category: TopicCategory) -> [Topic] { shown[category.rawValue] ?? [] }

    /// Keep topics for later, except ones the student already knows.
    mutating func add(_ topics: [Topic], to category: TopicCategory) {
        var known = Set((shown(in: category) + (waiting[category.rawValue] ?? [])).flatMap(\.names))
        for topic in topics where known.isDisjoint(with: topic.names) {
            known.formUnion(topic.names)
            waiting[category.rawValue, default: []].append(topic)
        }
    }

    /// The next topics to show. Fewer than `count` if there aren't enough.
    mutating func take(_ count: Int, from category: TopicCategory) -> [Topic] {
        let next = Array((waiting[category.rawValue] ?? []).prefix(count))
        waiting[category.rawValue]?.removeFirst(next.count)
        remember(next, in: category)
        return next
    }

    mutating func remember(_ topics: [Topic], in category: TopicCategory) {
        shown[category.rawValue] = (shown(in: category) + topics).suffix(Self.memory)
    }
}

private extension Topic {
    /// Gemini may ask something else under the same label, which would look like a repeat.
    var names: Set<String> { [label.lowercased(), prompt.lowercased()] }
}
