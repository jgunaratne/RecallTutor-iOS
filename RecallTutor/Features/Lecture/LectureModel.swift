import Foundation
import Observation
import RecallTutorCore

/// The lecture on screen: writing it, and the quiz and voice tutor that go with it.
@MainActor @Observable
final class LectureModel {
    private static let deeperPrompt = "Now go deeper on this topic. Cover advanced concepts, subtleties, edge cases, and related ideas that you haven't covered yet. Don't repeat what you already explained — build on it."
    /// Shorter answers have too little in them to ask about.
    private static let minimumLengthForQuiz = 100

    let history: ConversationHistory

    /// The conversation the lecture belongs to. `nil` on the home screen.
    private(set) var conversationID: UUID?
    private(set) var messages: [ChatMessage] = []
    /// The latest answer, split into cards.
    private(set) var cards: [String] = []
    private(set) var isWriting = false
    private(set) var errorMessage: String?

    private(set) var quiz: QuizModel?
    private(set) var voiceTutor: VoiceTutor?

    /// Shows the screen for adding a Gemini key.
    var showsKeySetup = false
    /// What the student was doing when it turned out there was no key.
    @ObservationIgnored private var actionWaitingForKey: (() -> Void)?

    private let preferences: StudyPreferences
    private let settings = AISettings.shared
    @ObservationIgnored private var writingTask: Task<Void, Never>?

    init(history: ConversationHistory, preferences: StudyPreferences) {
        self.history = history
        self.preferences = preferences
        #if DEBUG
        // For taking screenshots: open the latest lecture right away.
        if ProcessInfo.processInfo.environment["RECALLTUTOR_AUTOSELECT"] != nil, let latest = history.conversations.first {
            open(latest)
        }
        #endif
    }

    /// Changes when a different lecture is on screen, and not while it's being written.
    var lectureID: String {
        "\(conversationID?.uuidString ?? "")-\(messages.count { $0.role == .user })"
    }

    var isOpen: Bool { !messages.isEmpty }
    var topicPrompt: String? { messages.first { $0.role == .user }?.content }
    /// The answer was never finished, or never started.
    var isUnfinished: Bool { messages.last?.role == .user }

    /// The last card is still being written while the lecture streams in. Read too early,
    /// the voice tutor would start over once it's complete.
    var finishedCards: [String] { isWriting ? cards.dropLast() : cards }

    var canTakeQuiz: Bool {
        guard !isWriting, let last = messages.last, last.role == .assistant else { return false }
        return last.content.count > Self.minimumLengthForQuiz
    }

    // MARK: - Opening and closing

    /// Open a topic. One that was studied before opens as it was, so that it isn't paid
    /// for twice.
    func open(topic prompt: String) {
        if let conversation = history.conversation(on: prompt) {
            open(conversation)
            // Finishes a lecture that was interrupted.
            write()
        } else {
            start(prompt)
        }
    }

    func open(_ conversation: Conversation) {
        close()
        conversationID = conversation.id
        // A deeper lecture that was interrupted shouldn't hide the one before it.
        let isInterrupted = conversation.hasLecture && conversation.messages.last?.role == .user
        show(isInterrupted ? conversation.messages.dropLast() : conversation.messages)
    }

    /// Write a lecture on a new topic, or on a known one again. The earlier lecture stays
    /// in the history, in case this one fails.
    func start(_ prompt: String) {
        let prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, hasKey(for: { [weak self] in self?.start(prompt) }) else { return }
        close()
        let conversation = history.start(with: prompt)
        conversationID = conversation.id
        show(conversation.messages)
        write()
    }

    /// Go back to the home screen.
    func close() {
        writingTask?.cancel()
        writingTask = nil
        isWriting = false
        hangUp()
        endQuiz()
        conversationID = nil
        errorMessage = nil
        show([])
    }

    func delete(_ conversation: Conversation) {
        if conversation.id == conversationID { close() }
        history.delete(conversation.id)
    }

    private func show(_ messages: [ChatMessage]) {
        self.messages = messages
        let last = messages.last
        cards = last?.role == .assistant ? CardSplitter.splitIntoCards(last?.content ?? "") : []
    }

    // MARK: - Without a key

    /// Whether there's a key. If not, asks for one, and does `action` once it's there.
    private func hasKey(for action: @escaping () -> Void) -> Bool {
        if !settings.hasKey {
            actionWaitingForKey = action
            showsKeySetup = true
        }
        return settings.hasKey
    }

    /// Carry on with what the student was doing, unless they decided not to add a key.
    func keySetupClosed() {
        let action = actionWaitingForKey
        actionWaitingForKey = nil
        if settings.hasKey { action?() }
    }

    // MARK: - Writing

    /// Continue the topic with a more advanced lecture.
    func goDeeper() {
        guard let conversationID, hasKey(for: { [weak self] in self?.goDeeper() }) else { return }
        endQuiz()
        // It has the old cards.
        hangUp()
        show(messages + [ChatMessage(role: .user, content: Self.deeperPrompt)])
        save(to: conversationID)
        write()
    }

    /// Write the missing answer to the last question.
    func write() {
        guard let conversationID, !isWriting, isUnfinished,
              hasKey(for: { [weak self] in self?.write() })
        else { return }
        errorMessage = nil
        isWriting = true
        let question = messages
        let lecture = settings.tutor.streamLecture(messages: question, readingLevel: preferences.readingLevel)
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
    func dismissError() {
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

    func startQuiz() {
        guard canTakeQuiz, let question = messages.last(where: { $0.role == .user }),
              hasKey(for: { [weak self] in self?.startQuiz() })
        else { return }
        quiz = QuizModel(
            game: QuizGame(topic: question.content, cards: cards),
            readingLevel: preferences.readingLevel,
            voiceTutor: voiceTutor,
            onFinish: { [weak self] in self?.record($0) })
    }

    /// Return to the lecture.
    func endQuiz() {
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
    func turnedToCard(_ index: Int) {
        guard settings.hasKey, let topicPrompt else { return }
        if voiceTutor == nil {
            voiceTutor = VoiceTutor(topic: topicPrompt, readingLevel: preferences.readingLevel)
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
