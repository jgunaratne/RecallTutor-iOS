import Foundation
import Observation

/// The lecture on screen: writing it, and the quiz and voice tutor that go with it.
@MainActor @Observable
public final class LectureModel {
    private static let deeperPrompt = "Now go deeper on this topic. Cover advanced concepts, subtleties, edge cases, and related ideas that you haven't covered yet. Don't repeat what you already explained — build on it."
    /// Shorter answers have too little in them to ask about.
    private static let minimumLengthForQuiz = 100

    public let history: ConversationHistory

    /// The conversation the lecture belongs to. `nil` on the home screen.
    public private(set) var conversationID: UUID?
    public private(set) var messages: [ChatMessage] = []
    /// The latest answer, split into cards.
    public private(set) var cards: [String] = []
    public private(set) var isWriting = false
    public private(set) var errorMessage: String?

    public private(set) var quiz: QuizModel?
    public private(set) var voiceTutor: VoiceTutor?

    /// Shows the screen for adding a Gemini key.
    public var showsKeySetup = false
    /// What the student was doing when it turned out there was no key.
    @ObservationIgnored private var actionWaitingForKey: (@MainActor () -> Void)?

    private let preferences: StudyPreferences
    private let access: any GeminiAccess
    @ObservationIgnored private let makeVoiceTutor: @MainActor (_ topic: String, ReadingLevel) -> VoiceTutor
    @ObservationIgnored private var writingTask: Task<Void, Never>?

    public init(
        history: ConversationHistory, preferences: StudyPreferences, access: any GeminiAccess,
        makeVoiceTutor: @escaping @MainActor (_ topic: String, ReadingLevel) -> VoiceTutor
    ) {
        self.history = history
        self.preferences = preferences
        self.access = access
        self.makeVoiceTutor = makeVoiceTutor
    }

    /// Changes when a different lecture is on screen, and not while it's being written.
    public var lectureID: String {
        "\(conversationID?.uuidString ?? "")-\(messages.count { $0.role == .user })"
    }

    public var isOpen: Bool { !messages.isEmpty }
    /// What the lecture is about, short enough for a header.
    public var title: String { topicPrompt.map(Conversation.title(for:)) ?? "" }
    public var topicPrompt: String? { messages.first { $0.role == .user }?.content }
    /// The answer was never finished, or never started.
    public var isUnfinished: Bool { messages.last?.role == .user }

    /// The last card is still being written while the lecture streams in. Read too early,
    /// the voice tutor would start over once it's complete.
    public var finishedCards: [String] { isWriting ? cards.dropLast() : cards }

    public var canTakeQuiz: Bool {
        guard !isWriting, let last = messages.last, last.role == .assistant else { return false }
        return last.content.count > Self.minimumLengthForQuiz
    }

    // MARK: - Opening and closing

    /// Open a topic. One that was studied before opens as it was, so that it isn't paid
    /// for twice.
    public func open(topic prompt: String) {
        if let conversation = history.conversation(on: prompt) {
            open(conversation)
            // Finishes a lecture that was interrupted.
            write()
        } else {
            start(prompt)
        }
    }

    public func open(_ conversation: Conversation) {
        close()
        conversationID = conversation.id
        // A deeper lecture that was interrupted shouldn't hide the one before it.
        let isInterrupted = conversation.hasLecture && conversation.messages.last?.role == .user
        show(isInterrupted ? conversation.messages.dropLast() : conversation.messages)
    }

    /// Write a lecture on a new topic, or on a known one again. The earlier lecture stays
    /// in the history, in case this one fails.
    public func start(_ prompt: String) {
        let prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, tutor(for: { [weak self] in self?.start(prompt) }) != nil else { return }
        close()
        let conversation = history.start(with: prompt)
        conversationID = conversation.id
        show(conversation.messages)
        write()
    }

    /// Go back to the home screen.
    public func close() {
        writingTask?.cancel()
        writingTask = nil
        isWriting = false
        hangUp()
        endQuiz()
        conversationID = nil
        errorMessage = nil
        show([])
    }

    public func delete(_ conversation: Conversation) {
        if conversation.id == conversationID { close() }
        history.delete(conversation.id)
    }

    private func show(_ messages: [ChatMessage]) {
        self.messages = messages
        let last = messages.last
        cards = last?.role == .assistant ? CardSplitter.splitIntoCards(last?.content ?? "") : []
    }

    // MARK: - Without a key

    /// The tutor, if there's a key. If not, asks for one, and does `action` once it's there.
    private func tutor(for action: @escaping @MainActor () -> Void) -> TutorAI? {
        if let tutor = access.tutor { return tutor }
        actionWaitingForKey = action
        showsKeySetup = true
        return nil
    }

    /// Carry on with what the student was doing, unless they decided not to add a key.
    public func keySetupClosed() {
        let action = actionWaitingForKey
        actionWaitingForKey = nil
        if access.hasKey { action?() }
    }

    // MARK: - Writing

    /// Continue the topic with a more advanced lecture.
    public func goDeeper() {
        guard let conversationID, tutor(for: { [weak self] in self?.goDeeper() }) != nil else { return }
        endQuiz()
        // It has the old cards.
        hangUp()
        show(messages + [ChatMessage(role: .user, content: Self.deeperPrompt)])
        save(to: conversationID)
        write()
    }

    /// Write the missing answer to the last question.
    public func write() {
        guard let conversationID, !isWriting, isUnfinished,
              let tutor = tutor(for: { [weak self] in self?.write() })
        else { return }
        errorMessage = nil
        isWriting = true
        let question = messages
        let lecture = tutor.streamLecture(messages: question, readingLevel: preferences.readingLevel)
        writingTask = Task {
            do {
                var answer = ""
                for try await text in lecture {
                    answer += text
                    show(question + [ChatMessage(role: .assistant, content: answer)])
                }
                // A cancelled stream just ends. Half a lecture must not be saved as a whole one.
                guard !Task.isCancelled else { return }
                save(to: conversationID)
            } catch {
                guard !Task.isCancelled else { return }
                show(question)
                errorMessage = error.localizedDescription
            }
            isWriting = false
        }
    }

    private func save(to conversationID: UUID) {
        history.update(conversationID) { $0.messages = messages }
    }

    /// Forget about the question that couldn't be answered, and return to the lecture
    /// before it, or to the home screen.
    public func dismissError() {
        errorMessage = nil
        guard isUnfinished, !isWriting, let conversationID else { return }
        let earlier = messages.dropLast()
        if earlier.isEmpty {
            close()
            history.delete(conversationID)
        } else {
            show(Array(earlier))
            save(to: conversationID)
        }
    }

    // MARK: - Quiz

    public func startQuiz() {
        guard canTakeQuiz, let question = messages.last(where: { $0.role == .user }),
              let tutor = tutor(for: { [weak self] in self?.startQuiz() })
        else { return }
        quiz = QuizModel(
            game: QuizGame(topic: question.content, cards: cards),
            readingLevel: preferences.readingLevel,
            tutor: tutor,
            voiceTutor: voiceTutor,
            onFinish: { [weak self] in self?.record($0) })
    }

    /// Return to the lecture.
    public func endQuiz() {
        guard let quiz else { return }
        quiz.stop()
        self.quiz = nil
        voiceTutor?.quizStateChanged(isActive: false)
    }

    /// - Returns: How well the topic was known before the quiz, and how well now.
    private func record(_ result: QuizRecord) -> MasteryChange? {
        guard let conversationID, let before = history[conversationID] else { return nil }
        history.update(conversationID) { $0.quizzes.append(result) }
        guard let after = history[conversationID] else { return nil }
        return MasteryChange(before: Mastery.compute(for: before).level, after: Mastery.compute(for: after))
    }

    // MARK: - Voice tutor

    /// Keeps the voice tutor on the card on screen. It's called in as the lecture opens.
    public func turnedToCard(_ index: Int) {
        guard access.hasKey, let topicPrompt else { return }
        if voiceTutor == nil {
            voiceTutor = makeVoiceTutor(topicPrompt, preferences.readingLevel)
            voiceTutor?.connect()
        } else if voiceTutor?.status == .error {
            // Worth another try. Students turn cards slowly enough for this not to add up.
            voiceTutor?.connect()
        }
        voiceTutor?.updateCards(finishedCards, current: index)
    }

    private func hangUp() {
        voiceTutor?.disconnect()
        voiceTutor = nil
    }
}
