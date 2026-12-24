/// Where the models get the student's key from. The app keeps it in the Keychain, and
/// tests bring their own.
@MainActor
public protocol GeminiAccess: AnyObject {
    /// `nil` without a key.
    var client: GeminiClient? { get }
}

extension GeminiAccess {
    public var hasKey: Bool { client != nil }

    /// `nil` without a key.
    var tutor: TutorAI? { client.map(TutorAI.init) }
}
