import AVFoundation
import Observation
import RecallTutorCore

/// The speaker and microphone of the voice tutor.
///
/// Both run on one engine with Apple's voice processing, the same as a phone call. It
/// removes the tutor's voice from the microphone, which only works when one engine
/// handles both directions.
///
/// The microphone isn't touched until the first question. From then on it stays part of
/// the engine, muted between questions, because adding and removing it changes the
/// speaker volume and cuts out the sound.
@MainActor
final class TutorAudio: VoiceAudio {
    /// How long to wait for more speech once everything has played, in case the
    /// server's "turn complete" never comes.
    private static let drainGrace: Duration = .milliseconds(1200)
    /// Speech held back at the start of a turn, so a late second chunk can't make the
    /// first words stutter.
    private static let preroll: TimeInterval = 0.2

    /// Microphone audio while it's open, as 16 kHz mono 16-bit PCM.
    var onMicrophone: (Data) -> Void = { _ in }
    /// The last of a turn has been heard.
    var onPlaybackFinished: () -> Void = {}
    /// The audio stopped for good, such as when a phone call comes in.
    var onStopped: (String) -> Void = { _ in }

    private(set) var isMicrophoneOpen = false
    var isRunning: Bool { engine != nil }

    private var engine: AVAudioEngine?
    private var speaker: AVAudioPlayerNode?
    private var hasMicrophone = false
    private var microphoneTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []

    private var turn = Turn()
    private var drainTask: Task<Void, Never>?
    /// Goes up when playback is cut short, to tell which buffers no longer count.
    private var generation = 0

    /// One stretch of the tutor's speech.
    private struct Turn {
        /// Waiting for enough of a head start, or `nil` once playing.
        var held: [AVAudioPCMBuffer]?
        var scheduledCount = 0
        /// The server has sent everything.
        var isComplete = false
        /// `onPlaybackFinished` has been called.
        var isFinished = true
    }

    enum AudioError: LocalizedError {
        case noMicrophone

        var errorDescription: String? { "The microphone isn't available right now." }
    }

    // MARK: - Starting and stopping

    func start() throws {
        guard engine == nil else { return }
        let session = AVAudioSession.sharedInstance()
        // Headphones and headsets are used when connected, and the loudspeaker otherwise.
        // Already set up for the microphone, so that the volume is the same with it.
        try session.setCategory(
            .playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setPreferredSampleRate(48_000)
        try session.setActive(true)
        do {
            try startEngine(withMicrophone: false)
        } catch {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw error
        }
        observeChanges()
    }

    func stop() {
        guard engine != nil || !observers.isEmpty else { return }
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        isMicrophoneOpen = false
        stopEngine()
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            Log.error(.liveAudio, "Couldn't deactivate the audio session: \(error.localizedDescription)")
        }
    }

    private func startEngine(withMicrophone: Bool) throws {
        let engine = AVAudioEngine()
        var microphoneFormat: AVAudioFormat?
        if withMicrophone {
            do {
                try engine.inputNode.setVoiceProcessingEnabled(true)
            } catch {
                // The tutor is quiet while the student asks, so there's little to cancel.
                Log.error(.liveAudio, "No echo cancellation: \(error.localizedDescription)")
            }
            let format = engine.inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw AudioError.noMicrophone }
            microphoneFormat = format
        }

        let speaker = AVAudioPlayerNode()
        engine.attach(speaker)
        // The mixer converts from 24 kHz to whatever the speaker uses.
        engine.connect(speaker, to: engine.mainMixerNode, format: Self.speechFormat)

        self.engine = engine
        self.speaker = speaker
        if let microphoneFormat { listen(on: engine.inputNode, format: microphoneFormat) }
        do {
            engine.prepare()
            try engine.start()
        } catch {
            stopEngine()
            throw error
        }
        speaker.play()
        Log.info(.liveAudio, "Audio started\(withMicrophone ? " with the microphone" : "")")
    }

    private func stopEngine() {
        microphoneTask?.cancel()
        microphoneTask = nil
        endTurn()
        // Asking an engine for its input adds one, so only if it's in use.
        if hasMicrophone { engine?.inputNode.removeTap(onBus: 0) }
        hasMicrophone = false
        speaker?.stop()
        engine?.stop()
        engine = nil
        speaker = nil
    }

    /// Plugging in headphones and the like stops the engine, and the new device can use
    /// another sample rate. A phone call takes the audio away altogether.
    private func observeChanges() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in self?.restartIfStopped() }
            },
            center.addObserver(
                forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
            ) { [weak self] note in
                let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
                Task { @MainActor [weak self] in
                    self?.onStopped("The voice tutor stopped because something else needed the audio.")
                }
            },
            center.addObserver(
                forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in self?.onStopped("The voice tutor stopped because the audio did.") }
            },
        ]
    }

    private func restartIfStopped() {
        guard let engine, !engine.isRunning else { return }
        let wasSpeaking = !turn.isFinished
        do {
            try restart(withMicrophone: hasMicrophone)
            // What was playing is gone.
            if wasSpeaking { onPlaybackFinished() }
        } catch {
            Log.error(.liveAudio, "Couldn't restart: \(error.localizedDescription)")
            onStopped("The voice tutor stopped because the audio did.")
        }
    }

    private func restart(withMicrophone: Bool) throws {
        stopEngine()
        try startEngine(withMicrophone: withMicrophone)
        muteMicrophone(!isMicrophoneOpen)
    }

    // MARK: - The microphone

    func requestMicrophone() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    /// Needs permission to record.
    func openMicrophone() throws {
        guard isRunning, !isMicrophoneOpen else { return }
        isMicrophoneOpen = true
        guard !hasMicrophone else { return muteMicrophone(false) }
        do {
            try restart(withMicrophone: true)
        } catch {
            isMicrophoneOpen = false
            // Keep the tutor audible. If that fails too, there's nothing left to play on.
            if !isRunning { try? startEngine(withMicrophone: false) }
            throw error
        }
    }

    func closeMicrophone() {
        guard isMicrophoneOpen else { return }
        isMicrophoneOpen = false
        muteMicrophone(true)
    }

    private func muteMicrophone(_ isMuted: Bool) {
        guard hasMicrophone, let input = engine?.inputNode, input.isVoiceProcessingEnabled else { return }
        input.isVoiceProcessingInputMuted = isMuted
    }

    private func listen(on input: AVAudioInputNode, format: AVAudioFormat) {
        hasMicrophone = true
        // A stream keeps the chunks in order on their way to the main actor.
        let (chunks, continuation) = AsyncStream.makeStream(of: Data.self)
        input.installTap(
            onBus: 0, bufferSize: 2048, format: format,
            block: Self.microphoneTap(rate: format.sampleRate, into: continuation))
        microphoneTask = Task { [weak self] in
            for await chunk in chunks {
                guard let self, !Task.isCancelled else { return }
                if isMicrophoneOpen { onMicrophone(chunk) }
            }
        }
    }

    /// The system calls this on its own thread, so it's made outside the main actor and
    /// only hands over finished values.
    private nonisolated static func microphoneTap(
        rate: Double, into continuation: AsyncStream<Data>.Continuation
    ) -> AVAudioNodeTapBlock {
        var encoder = MicrophoneEncoder(inputRate: rate)
        return { buffer, _ in
            // Voice processing can add channels. The first is the voice.
            guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            continuation.yield(encoder.encode(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength))))
        }
    }

    // MARK: - The tutor's speech

    /// Get ready for the tutor to speak.
    func beginTurn() {
        drainTask?.cancel()
        turn = Turn(held: [], scheduledCount: turn.scheduledCount, isFinished: false)
    }

    /// Play a chunk of speech.
    func play(_ speech: Data) {
        guard let buffer = Self.buffer(of: speech) else { return }
        guard turn.held != nil else {
            schedule(buffer)
            return
        }
        turn.held?.append(buffer)
        let held = (turn.held ?? []).reduce(0) { $0 + Double($1.frameLength) / $1.format.sampleRate }
        if held >= Self.preroll { releaseHeldSpeech() }
    }

    /// The server has sent all of the turn. It ends once that has played.
    func completeTurn() {
        turn.isComplete = true
        releaseHeldSpeech()
        if turn.scheduledCount == 0 { finishTurn() }
    }

    /// Stop speaking right now.
    func flush() {
        endTurn()
        speaker?.stop()
        if engine?.isRunning == true { speaker?.play() }
    }

    private func endTurn() {
        generation += 1
        drainTask?.cancel()
        turn = Turn()
    }

    private func releaseHeldSpeech() {
        let held = turn.held ?? []
        turn.held = nil
        held.forEach(schedule)
    }

    private func schedule(_ buffer: AVAudioPCMBuffer) {
        // Playing on a stopped engine raises an exception Swift can't catch.
        guard let speaker, let engine, engine.isRunning else { return }
        drainTask?.cancel()
        turn.isFinished = false
        turn.scheduledCount += 1
        // `.dataPlayedBack` waits until the speech has been heard, not just read.
        let generation = generation
        speaker.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor [weak self] in self?.bufferPlayed(in: generation) }
        }
        if !speaker.isPlaying { speaker.play() }
    }

    private func bufferPlayed(in generation: Int) {
        guard generation == self.generation else { return }
        turn.scheduledCount = max(turn.scheduledCount - 1, 0)
        guard turn.scheduledCount == 0 else { return }
        if turn.isComplete {
            finishTurn()
        } else {
            drainTask?.cancel()
            drainTask = Task { [weak self] in
                try? await Task.sleep(for: Self.drainGrace)
                guard !Task.isCancelled, let self, turn.scheduledCount == 0 else { return }
                finishTurn()
            }
        }
    }

    private func finishTurn() {
        guard !turn.isFinished else { return }
        turn.isFinished = true
        drainTask?.cancel()
        onPlaybackFinished()
    }

    // MARK: - Buffers

    private static let speechFormat = AVAudioFormat(
        standardFormatWithSampleRate: SpeechSamples.sampleRate, channels: 1)!

    private static func buffer(of speech: Data) -> AVAudioPCMBuffer? {
        let samples = SpeechSamples.decode(speech)
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(
                pcmFormat: speechFormat, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0]
        else { return nil }
        channel.update(from: samples, count: samples.count)
        buffer.frameLength = buffer.frameCapacity
        return buffer
    }
}
