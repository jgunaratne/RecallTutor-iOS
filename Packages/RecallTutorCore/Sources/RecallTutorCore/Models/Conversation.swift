import Foundation

public struct ChatMessage: Codable, Equatable, Sendable {
    public enum Role: String, Codable, Sendable {
        case user, assistant
    }

    public var role: Role
    public var content: String

    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

/// The result of one quiz.
public struct QuizRecord: Codable, Equatable, Sendable {
    public var score: Int
    public var total: Int
    public var takenAt: Date

    public init(score: Int, total: Int, takenAt: Date = Date()) {
        self.score = score
        self.total = total
        self.takenAt = takenAt
    }
}

/// A topic the student has studied: its lectures and quizzes.
public struct Conversation: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var messages: [ChatMessage]
    public var quizzes: [QuizRecord]
    public let createdAt: Date
    public var updatedAt: Date

    public init(startingWith prompt: String, at date: Date = Date()) {
        id = UUID()
        title = Self.title(for: prompt)
        messages = [ChatMessage(role: .user, content: prompt)]
        quizzes = []
        createdAt = date
        updatedAt = date
    }

    /// What the student asked first, which is what the topic goes by.
    public var topicPrompt: String? { messages.first { $0.role == .user }?.content }

    /// False if the only lecture was interrupted or failed.
    public var hasLecture: Bool { messages.contains { $0.role == .assistant && !$0.content.isEmpty } }

    private static func title(for prompt: String) -> String {
        let firstLine = prompt.split(separator: "\n").first.map(String.init) ?? prompt
        return firstLine.count > 80 ? firstLine.prefix(80) + "…" : firstLine
    }
}
