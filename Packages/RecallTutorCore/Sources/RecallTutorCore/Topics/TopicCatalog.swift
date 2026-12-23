/// Topics that come with the app, for when there's no key or Gemini can't be reached.
/// All but the careers ones depend on the reading level.
public enum TopicCatalog {
    private static let pools: [ReadingLevel: [TopicCategory: [Topic]]] = [
        .elementary: [
            .science: elementaryScience,
            .humanities: elementaryHumanities,
            .socialScience: elementarySocialScience,
            .business: elementaryBusiness,
            .technology: elementaryTechnology,
        ],
        .middle: [
            .science: middleSchoolScience,
            .humanities: middleSchoolHumanities,
            .socialScience: middleSchoolSocialScience,
            .business: middleSchoolBusiness,
            .technology: middleSchoolTechnology,
        ],
        .high: [
            .science: highSchoolScience,
            .humanities: highSchoolHumanities,
            .socialScience: highSchoolSocialScience,
            .business: highSchoolBusiness,
            .technology: highSchoolTechnology,
        ],
        .university: [
            .science: universityScience,
            .humanities: universityHumanities,
            .socialScience: universitySocialScience,
            .business: universityBusiness,
            .technology: universityTechnology,
        ],
    ]

    /// Random topics for a section, leaving out `excluding` prompts. Fewer than `count`, or
    /// none, once they have all been shown.
    public static func pick(
        _ category: TopicCategory, level: ReadingLevel, count: Int = 5, excluding: Set<String> = []
    ) -> [Topic] {
        let pool = category == .careers ? careersTopics : pools[level]?[category] ?? []
        return Array(pool.filter { !excluding.contains($0.prompt) }.shuffled().prefix(count))
    }
}
