import Foundation

/// What can go wrong with an AI request, worded for the person using the app.
public enum AIError: LocalizedError, Equatable {
    case emptyResponse
    /// Gemini declined to answer.
    case blocked
    /// Gemini refused or failed the request.
    case provider(detail: String)
    /// No key has been added yet.
    case missingAPIKey
    /// A problem with the user's own key, with a message they can act on.
    case apiKey(String)

    public var errorDescription: String? {
        switch self {
        case .emptyResponse: "There was no answer. Try again in a moment."
        case .blocked: "Gemini wouldn't answer that. Try asking another way."
        case .provider(let detail): detail
        case .missingAPIKey: "Add a Gemini key in Settings to use this."
        case .apiKey(let message): message
        }
    }
}
