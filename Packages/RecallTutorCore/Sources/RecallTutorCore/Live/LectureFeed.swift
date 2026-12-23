import Foundation

/// Works out what the voice tutor still needs to be told about a lecture, and what to
/// say when the student turns to a card.
public struct LectureFeed: Sendable {
    /// Finished cards only. One that's still being written would be read half done, and
    /// then again once it's complete.
    private var cards: [String] = []
    private var current: Int?

    /// What the server has been given in this conversation.
    private var sent: Set<String> = []
    private var explained: Set<String> = []
    private var lastExplained: String?

    public init() {}

    /// The tutor has started the lecture, so it shouldn't introduce the topic again.
    public var hasIntroduced: Bool { lastExplained != nil }

    private var currentCard: String? {
        current.flatMap { cards.indices.contains($0) ? cards[$0] : nil }
    }

    public mutating func update(cards: [String], current: Int) {
        self.cards = cards
        self.current = current
    }

    /// The server lost the conversation, so everything has to be sent again.
    public mutating func startOver() { sent = [] }

    /// What to say about the card on screen, or `nil` if the tutor has already been asked
    /// to talk about it since the student turned to it.
    public mutating func takePrompt() -> String? {
        guard let card = currentCard, card != lastExplained else { return nil }
        defer {
            sent.insert(card)
            explained.insert(card)
            lastExplained = card
        }
        if !hasIntroduced {
            return """
                [FIRST CARD]
                \(card)

                Begin now. Start by giving a brief, enthusiastic introduction to the topic, then explain the content of this first card. Keep it conversational and engaging. Do NOT greet me or say hello.
                """
        }
        if explained.contains(card) {
            return """
                [CURRENT CARD — the student flipped back to this card]
                \(card)

                The student returned to this card to review it. Briefly recap its key point in a fresh way — one or two sentences, don't repeat your earlier explanation word for word.
                """
        }
        return """
            [CURRENT CARD — the student just flipped to this card]
            \(card)

            The student just moved to this card. Explain its content naturally, building on what you've already covered. Keep it brief and conversational.
            """
    }

    /// Asks the tutor to pick up where it was cut off.
    public mutating func resumePrompt(because situation: String) -> String? {
        guard hasIntroduced, let card = currentCard else { return nil }
        sent.insert(card)
        return """
            [CURRENT CARD]
            \(card)

            \(situation) Pick up from this card — do NOT greet me, re-introduce the topic, or start the lecture over. Briefly continue explaining this card's content.
            """
    }

    /// Cards the tutor hasn't seen, to draw on when answering questions.
    public mutating func takeContext() -> String? {
        let new = cards.enumerated().filter { !sent.contains($0.element) }
        guard !new.isEmpty else { return nil }
        sent.formUnion(new.map(\.element))
        return new.map { "[CARD \($0.offset + 1) CONTENT]\n\($0.element)" }.joined(separator: "\n\n")
    }
}
