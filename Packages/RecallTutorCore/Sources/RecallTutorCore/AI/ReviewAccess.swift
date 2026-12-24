import Foundation

/// Lets App Review try the app without being given a Gemini key. The reviewer enters a code
/// where a key would go, and our server swaps it for a key.
public struct ReviewAccess: Sendable {
    private static let endpoint = URL(string: "https://gunaratne.com/recall-tutor/review")!

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Codes look like RECALL-XXXXX-XXXXX-XXXXX-XXXXX, which a Gemini key never does.
    public static func isCode(_ text: String) -> Bool {
        text.wholeMatch(of: /(?i)RECALL(-?[A-Z0-9]{5}){4}/) != nil
    }

    /// Keep the key in memory only, so it goes away when the review does.
    public func key(for code: String) async throws -> String {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["code": code])

        let (data, response) = try await session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200:
            return try JSONDecoder().decode(Reply.self, from: data).key
        case 403, 410:
            throw AIError.apiKey("That code isn't right, or it has expired. Check it and try again.")
        case 429:
            throw AIError.apiKey("Too many tries. Wait 15 minutes, then try again.")
        default:
            throw AIError.provider(detail: "That code can't be checked right now. Try again in a moment.")
        }
    }

    private struct Reply: Decodable {
        let key: String
    }
}
