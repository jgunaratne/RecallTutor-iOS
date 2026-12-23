import Foundation

/// How much the model reasons before answering. Thinking is billed as output and adds
/// delay, and Gemini's own default is `high`, so each feature asks for what it needs.
public enum ThinkingEffort: String, Sendable {
    case minimal, low, medium
}

/// One request for text.
public struct GenerationRequest: Sendable {
    public struct Turn: Sendable {
        public enum Role: String, Sendable { case user, model }

        public var role: Role
        public var text: String

        public init(role: Role, text: String) {
            self.role = role
            self.text = text
        }
    }

    public var turns: [Turn]
    public var systemPrompt: String?
    /// A JSON Schema the answer has to follow, as JSON text.
    public var schema: String?
    public var effort: ThinkingEffort

    public init(turns: [Turn], systemPrompt: String? = nil, schema: String? = nil, effort: ThinkingEffort = .low) {
        self.turns = turns
        self.systemPrompt = systemPrompt
        self.schema = schema
        self.effort = effort
    }

    public init(prompt: String, systemPrompt: String? = nil, schema: String? = nil, effort: ThinkingEffort = .low) {
        self.init(
            turns: [Turn(role: .user, text: prompt)], systemPrompt: systemPrompt, schema: schema, effort: effort)
    }
}
