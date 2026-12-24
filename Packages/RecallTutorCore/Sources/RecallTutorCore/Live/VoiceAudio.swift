import Foundation

/// The speaker and microphone, as far as the voice tutor is concerned.
@MainActor
public protocol VoiceAudio: AnyObject {
    /// Called with microphone audio while it's open: 16 kHz mono 16-bit PCM.
    var onMicrophone: (Data) -> Void { get set }
    /// Called when the last of a turn has been heard.
    var onPlaybackFinished: () -> Void { get set }
    /// Called when the audio stopped for good, such as when a phone call comes in.
    var onStopped: (String) -> Void { get set }

    /// Safe to call when it has started already.
    func start() throws
    func stop()

    /// Ask for permission to record, if that hasn't been done.
    func requestMicrophone() async -> Bool
    func openMicrophone() throws
    func closeMicrophone()

    /// Get ready for the tutor to speak.
    func beginTurn()
    /// Play a chunk of speech: 24 kHz mono 16-bit PCM.
    func play(_ speech: Data)
    /// There's no more speech in this turn.
    func completeTurn()
    /// Stop speaking right now.
    func flush()
}
