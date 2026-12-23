import Foundation
import Observation

/// Everything the student has studied, most recent first. Saved whenever it changes.
@MainActor @Observable
public final class ConversationHistory {
    public private(set) var conversations: [Conversation]

    @ObservationIgnored private let file: JSONFile<[Conversation]>

    public init(fileURL: URL = .documentsDirectory.appending(path: "recalltutor_history.json")) {
        file = JSONFile(url: fileURL)
        conversations = file.load() ?? []
    }

    public subscript(id: UUID) -> Conversation? {
        conversations.first { $0.id == id }
    }

    /// What the student has on a topic: the newest lecture, or one that was never finished.
    public func conversation(on prompt: String) -> Conversation? {
        let all = conversations.filter { $0.topicPrompt == prompt }
        return all.first(where: \.hasLecture) ?? all.first
    }

    /// How far the student got with each topic, by its prompt.
    public var topicStatus: [String: TopicStatus] {
        var status: [String: TopicStatus] = [:]
        for conversation in conversations {
            guard let prompt = conversation.topicPrompt else { continue }
            if !conversation.quizzes.isEmpty {
                status[prompt] = .quizzed
            } else if status[prompt] == nil {
                status[prompt] = .started
            }
        }
        return status
    }

    public func start(with prompt: String) -> Conversation {
        let conversation = Conversation(startingWith: prompt)
        conversations.insert(conversation, at: 0)
        save()
        return conversation
    }

    /// Change a conversation, which makes it the most recent.
    public func update(_ id: UUID, _ change: (inout Conversation) -> Void) {
        guard let index = conversations.firstIndex(where: { $0.id == id }) else { return }
        var conversation = conversations.remove(at: index)
        change(&conversation)
        conversation.updatedAt = Date()
        conversations.insert(conversation, at: 0)
        save()
    }

    public func delete(_ id: UUID) {
        conversations.removeAll { $0.id == id }
        save()
    }

    private func save() { file.save(conversations) }
}
