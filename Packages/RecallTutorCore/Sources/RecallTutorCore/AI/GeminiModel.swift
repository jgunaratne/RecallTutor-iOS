/// The Gemini models the app uses. This is the only place they're named.
public enum GeminiModel {
    /// Lectures, quizzes, feedback, topics and video scripts.
    public static let text = "gemini-helium"
    /// The voice tutor.
    public static let live = "gemini-live-1"
    /// Card illustrations.
    public static let image = "gemini-nano-banana-3"
    /// Video narration.
    public static let speech = "gemini-3.8-flash-tts"
    /// Video scenes.
    public static let video = "gemini-omni-1.2-flash"
}
