/// A suggestion on the home screen.
public struct Topic: Codable, Hashable, Sendable {
    public var label: String
    public var prompt: String

    public init(label: String, prompt: String) {
        self.label = label
        self.prompt = prompt
    }
}

public enum TopicStatus: Sendable {
    /// Has a lecture, and no quiz has been taken.
    case started
    case quizzed
}
