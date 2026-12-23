public enum VideoLength: String, CaseIterable, Identifiable, Sendable {
    case thirtySeconds, oneMinute, threeMinutes

    /// Gemini Omni makes scenes of 3 to 15 seconds.
    public static let secondsPerScene = 10

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .thirtySeconds: "30 second video"
        case .oneMinute: "1 minute video"
        case .threeMinutes: "3 minute video"
        }
    }

    public var seconds: Int {
        switch self {
        case .thirtySeconds: 30
        case .oneMinute: 60
        case .threeMinutes: 180
        }
    }

    public var sceneCount: Int { seconds / Self.secondsPerScene }

    /// A little slower than people talk, so that the narration fits.
    var narrationWords: Int { seconds * 140 / 60 }
}
