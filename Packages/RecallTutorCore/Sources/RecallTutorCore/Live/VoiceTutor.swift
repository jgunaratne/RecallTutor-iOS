import Foundation
import Observation

/// The voice tutor for one lecture: the live connection, the microphone and speaker, and
/// what the tutor should be talking about.
@MainActor @Observable
public final class VoiceTutor {
    public let topic: String
    public let readingLevel: ReadingLevel
    /// Chosen once per lecture, so reconnecting doesn't change it.
    private let voice: String

    /// A copy of the connection's status, set along with everything that goes with it.
    public private(set) var status: LiveSessionStatus = .idle
    public private(set) var isMicOpen = false
    public private(set) var isSpeaking = false
    public private(set) var errorMessage: String?

    public var isMuted = false {
        didSet {
            guard isMuted != oldValue else { return }
            if isMuted {
                missedSpeech = isSpeaking
                stopTalking()
            } else if missedSpeech {
                missedSpeech = false
                resume(because: "The student muted you and has just unmuted.")
            }
        }
    }

    @ObservationIgnored private let access: any GeminiAccess
    @ObservationIgnored private let audio: any VoiceAudio
    @ObservationIgnored private let connection: LiveSession
    @ObservationIgnored private var feed = LectureFeed()

    /// What the tutor was last asked to talk about, to go back to if it's cut off.
    private enum Subject {
        case card
        case question(String)
        /// Reactions and the like, which aren't worth repeating.
        case remark
    }

    @ObservationIgnored private var subject = Subject.card
    /// Something to say that came up while there was no connection.
    @ObservationIgnored private var pendingPrompt: String?
    /// Asked to say something, and hasn't begun.
    @ObservationIgnored private var isReplyDue = false
    /// Stay quiet between the quiz opening and its first question.
    @ObservationIgnored private var isHeld = false
    @ObservationIgnored private var isInQuiz = false
    /// Speech was thrown away because of the mute button.
    @ObservationIgnored private var missedSpeech = false
    /// Pick up where the tutor left off once connected.
    @ObservationIgnored private var resumesWhenConnected = false
    /// Hung up because the app left the screen.
    @ObservationIgnored private var isSuspended = false
    @ObservationIgnored private var microphoneTask: Task<Void, Never>?

    public init(
        topic: String, readingLevel: ReadingLevel, access: any GeminiAccess, audio: any VoiceAudio,
        connection: LiveSession = LiveSession()
    ) {
        self.topic = topic
        self.readingLevel = readingLevel
        self.access = access
        self.audio = audio
        self.connection = connection
        voice = LiveTutorPrompts.voice(topic: topic, level: readingLevel)

        connection.handlers.statusChanged = { [weak self] in self?.statusChanged(to: $0) }
        connection.handlers.failed = { [weak self] in self?.errorMessage = $0 }
        connection.handlers.speechStarted = { [weak self] in self?.speechStarted() }
        connection.handlers.speech = { [weak self] in self?.play($0) }
        connection.handlers.turnCompleted = { [weak self] in self?.turnCompleted() }
        connection.handlers.interrupted = { [weak self] in self?.interrupted() }
        audio.onMicrophone = { [weak self] in self?.connection.sendAudio(base64: $0.base64EncodedString()) }
        audio.onPlaybackFinished = { [weak self] in self?.speechFinished() }
        audio.onStopped = { [weak self] in self?.fail($0) }
    }

    private var isConnected: Bool { status == .connected }

    /// Under way, or being connected.
    private var isLive: Bool {
        switch status {
        case .connecting, .connected, .reconnecting: true
        case .idle, .error: false
        }
    }

    // MARK: - Connecting

    public func connect() {
        // Someone who starts the tutor again wants to hear it.
        connect(resuming: true)
    }

    private func connect(resuming: Bool) {
        guard !isLive else { return }
        guard let key = access.client?.apiKey else {
            errorMessage = AIError.missingAPIKey.errorDescription
            return
        }
        errorMessage = nil
        isSuspended = false
        resumesWhenConnected = resuming
        connection.connect(
            apiKey: key, voice: voice,
            systemInstruction: LiveTutorPrompts.buildSystemInstruction(topic: topic, level: readingLevel))
    }

    /// Hang up. Safe at any time.
    public func disconnect() {
        isSuspended = false
        connection.disconnect()
    }

    private func fail(_ message: String) {
        connection.disconnect()
        errorMessage = message
        // Shows the button to reconnect.
        status = .error
    }

    /// iOS stops the audio and the connection of an app that isn't on screen, so hang up
    /// properly.
    public func suspend() {
        guard isLive else { return }
        let wasCutOff = isSpeaking || isReplyDue
        disconnect()
        isSuspended = true
        resumesWhenConnected = wasCutOff
    }

    public func resumeAfterSuspension() {
        guard isSuspended else { return }
        connect(resuming: resumesWhenConnected)
    }

    private func statusChanged(to status: LiveSessionStatus) {
        self.status = status
        switch status {
        case .connecting:
            break
        case .connected:
            errorMessage = nil
            connected()
        case .reconnecting:
            resumesWhenConnected = resumesWhenConnected || isSpeaking || isReplyDue
            if isMicOpen { errorMessage = "Connection dropped — ask again" }
            quiet()
        case .idle, .error:
            quiet()
            audio.stop()
        }
    }

    private func quiet() {
        microphoneTask?.cancel()
        closeMic()
        audio.flush()
        isSpeaking = false
        isReplyDue = false
    }

    private func connected() {
        do {
            try audio.start()
        } catch {
            Log.error(.liveAudio, "Couldn't start: \(error.localizedDescription)")
            fail("The voice tutor couldn't use the speaker.")
            return
        }
        if !connection.remembersConversation { feed.startOver() }

        let resumes = resumesWhenConnected
        resumesWhenConnected = false
        if let prompt = pendingPrompt {
            say(prompt)
        } else if !isInQuiz, let prompt = feed.takePrompt() {
            say(prompt)
        } else if resumes {
            resume(because: "The voice connection dropped for a moment and is back.")
        } else {
            sendContext()
        }
    }

    // MARK: - Talking

    /// Have the tutor respond to something, instead of whatever it's saying now.
    private func say(_ prompt: String) {
        guard isConnected else {
            pendingPrompt = prompt
            return
        }
        pendingPrompt = nil
        isHeld = false
        // A question that wasn't finished is dropped.
        closeMic()
        stopTalking()
        sendContext()
        isReplyDue = true
        connection.sendText(prompt)
    }

    private func stopTalking() {
        connection.discardTurn()
        audio.flush()
        isSpeaking = false
    }

    private func sendContext() {
        if let context = feed.takeContext() { connection.sendContext(context) }
    }

    /// Get the tutor talking again after it was cut off, about what the student is
    /// looking at.
    private func resume(because situation: String) {
        switch subject {
        case .card:
            if !isInQuiz, let prompt = feed.resumePrompt(because: situation) { say(prompt) }
        case .question(let question):
            say("[CURRENT QUIZ QUESTION]\n\(question)\n\n\(situation) Read this question out loud again, concisely. Do not reveal the correct answer.")
        case .remark:
            break
        }
    }

    private func speechStarted() {
        isReplyDue = false
        // The tutor is answering, so the question is over.
        closeMic()
    }

    private func play(_ speech: Data) {
        if isMuted {
            missedSpeech = true
            return
        }
        guard !isHeld else { return }
        if !isSpeaking {
            isSpeaking = true
            audio.beginTurn()
        }
        audio.play(speech)
    }

    private func turnCompleted() {
        isReplyDue = false
        audio.completeTurn()
    }

    private func interrupted() {
        audio.flush()
        isSpeaking = false
    }

    private func speechFinished() {
        isSpeaking = false
        connection.finishTurn()
        // Only between turns. New text can cut off whoever is speaking.
        if !isMicOpen, !isReplyDue { sendContext() }
    }

    // MARK: - Cards

    /// Follows the student through the lecture.
    /// - Parameter cards: Only the ones that are completely written.
    public func updateCards(_ cards: [String], current: Int) {
        feed.update(cards: cards, current: current)
        guard isConnected, !isInQuiz, let prompt = feed.takePrompt() else { return }
        subject = .card
        say(prompt)
    }

    // MARK: - Quiz

    public func quizStateChanged(isActive: Bool) {
        isInQuiz = isActive
        // Nothing said about the lecture so far should be heard over the quiz, and the
        // other way around.
        pendingPrompt = nil
        subject = isActive ? .remark : .card
        isHeld = isActive
        if isActive {
            closeMic()
            stopTalking()
        }
    }

    public func quizQuestionShown(_ question: String) {
        subject = .question(question)
        say("[QUIZ QUESTION]\n\(question)\n\nA quiz question has appeared! Read it out loud engagingly and let the student think about the answer. Do not reveal the correct answer.")
    }

    public func answerGiven(_ answer: String) {
        subject = .remark
        say("\(answer)\n\nReact to how the student answered. Be concise — one or two sentences. Be encouraging if correct, gently corrective if wrong. Then stop and wait for the next question.")
    }

    public func quizFinished(_ result: String) {
        subject = .remark
        say("\(result)\n\nThe quiz has ended and the student is looking at their scorecard. Give a short closing remark on their overall performance — celebrate a strong score, or be warm and encouraging about trying again if they struggled. Two sentences at most, then stop.")
    }

    // MARK: - Asking a question

    public func toggleMic() {
        if isMicOpen {
            closeMic()
        } else {
            openMic()
        }
    }

    private func openMic() {
        guard isConnected else { return }
        microphoneTask?.cancel()
        microphoneTask = Task { [weak self] in
            guard await self?.audio.requestMicrophone() == true else {
                self?.errorMessage = "Turn on the microphone in the Settings app"
                return
            }
            guard !Task.isCancelled, let self, isConnected, !isMicOpen else { return }
            // Asking means wanting to hear the answer.
            missedSpeech = false
            isMuted = false
            // It's the student's turn now. The tutor's may still be arriving, or about to.
            connection.discardTurn(evenIfNotStarted: isReplyDue)
            isReplyDue = false
            audio.flush()
            isSpeaking = false
            do {
                try audio.openMicrophone()
                isMicOpen = true
                errorMessage = nil
            } catch {
                Log.error(.liveAudio, "Couldn't open the microphone: \(error.localizedDescription)")
                errorMessage = "The microphone isn't available"
            }
        }
    }

    private func closeMic() {
        guard isMicOpen else { return }
        audio.closeMicrophone()
        isMicOpen = false
        connection.endAudio()
    }
}
