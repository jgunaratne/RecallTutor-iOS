/// Which cards get a picture, and what's in it.
public enum Illustration {
    /// Close to the shape it's shown in.
    public static let aspectRatio = "3:2"

    private static let count = 3
    private static let minimumCardLength = 150

    /// The cards with the most text, which need a visual break the most.
    public static func cardIndices(in cards: [String]) -> [Int] {
        guard cards.count > 1 else { return [] }
        return cards.enumerated()
            .filter { $0.element.count > minimumCardLength }
            .sorted { $0.element.count > $1.element.count }
            .prefix(count)
            .map(\.offset)
    }

    public static func prompt(for card: String) -> String {
        """
        Create a simple, clean educational illustration that visually \
        represents the key concept described below. Use a flat design \
        style with soft, harmonious colors on a light background. Do not \
        include any text, labels, or words in the image. The illustration \
        should be conceptual and elegant:

        \(card.prefix(600))
        """
    }
}
