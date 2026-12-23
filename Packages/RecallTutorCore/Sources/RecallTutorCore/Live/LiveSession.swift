import Foundation
import Observation

public enum LiveSessionStatus: String, Sendable {
    case idle, connecting, connected, reconnecting, error
}

/// A live voice conversation with Gemini over a WebSocket.
///
/// Takes 16 kHz microphone audio and gives back 24 kHz speech. When the server ends
/// a socket, which it does about once an hour, or the network drops, the session opens another and
/// picks the conversation back up.
@MainActor @Observable
public final class LiveSession {
    /// The events that happen during a conversation.
    public struct Handlers {
        public var statusChanged: (LiveSessionStatus) -> Void = { _ in }
        public var speechStarted: () -> Void = {}
        public var speech: (Data) -> Void = { _ in }
        public var turnCompleted: () -> Void = {}
        public var interrupted: () -> Void = {}
        /// The conversation failed, with a message for the user.
        public var failed: (String) -> Void = { _ in }

        public init() {}
    }

    /// How long to wait for things. Tests shorten these.
    struct Timing {
        /// The server sometimes accepts a socket and never finishes setup.
        var setupTimeout: Duration = .seconds(15)
        /// How long to go without sending audio. The server hangs up after two minutes,
        /// and proxies can do so sooner.
        var keepalive: Duration = .seconds(15)
        /// How long to skip speech for if the server never says that a turn ended.
        var discardLimit: Duration = .seconds(3)
        var reconnectBase: Duration = .seconds(1)
        var maxReconnects = 5
    }

    private nonisolated static let endpoint = URL(
        string: "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent")!

    /// Every Gemini voice model has this one.
    private nonisolated static let backupVoice = "Puck"

    public private(set) var status: LiveSessionStatus = .idle {
        didSet { handlers.statusChanged(status) }
    }

    @ObservationIgnored public var handlers = Handlers()

    private let url: URL
    private let timing: Timing

    @ObservationIgnored private var socket: LiveSocket?
    @ObservationIgnored private var apiKey = ""
    /// What the model speaks with. Not always what was asked for, see `handle(_:)`.
    public private(set) var voice = LiveSession.backupVoice
    @ObservationIgnored private var systemInstruction = ""

    /// The latest handle for picking this conversation up on a new socket.
    @ObservationIgnored private var resumptionHandle: String?
    @ObservationIgnored private var receivedGoAway = false
    /// Whether the server still knows what was said before the latest reconnect.
    public private(set) var remembersConversation = false
    /// Whether this conversation has got as far as being connected.
    @ObservationIgnored private var hasConnected = false
    @ObservationIgnored private var isSpeaking = false
    /// Skipping what's left of a turn, see `discardTurn(evenIfNotStarted:)`.
    @ObservationIgnored private var isDiscarding = false
    @ObservationIgnored private var reconnects = 0
    @ObservationIgnored private var hasSentAudio = false

    @ObservationIgnored private var reconnectTask: Task<Void, Never>?
    @ObservationIgnored private var setupTimeoutTask: Task<Void, Never>?
    @ObservationIgnored private var keepaliveTask: Task<Void, Never>?
    @ObservationIgnored private var discardTask: Task<Void, Never>?

    public convenience init() {
        self.init(url: Self.endpoint, timing: Timing())
    }

    init(url: URL, timing: Timing) {
        self.url = url
        self.timing = timing
    }

    // MARK: - Connecting

    /// Start a new conversation, ending any current one.
    public func connect(apiKey: String, voice: String, systemInstruction: String) {
        if status != .idle { disconnect() }
        self.apiKey = apiKey
        self.voice = voice
        self.systemInstruction = systemInstruction
        hasConnected = false
        // An earlier conversation that ended by itself can have left these.
        resumptionHandle = nil
        reconnects = 0
        openSocket()
    }

    public func disconnect() {
        closeSocket()
        reconnects = 0
        resumptionHandle = nil
        status = .idle
    }

    private func openSocket() {
        closeSocket()
        remembersConversation = resumptionHandle != nil
        status = .connecting

        let socket = LiveSocket(
            url: url, apiKey: apiKey,
            firstMessage: LiveRequest.setup(
                model: GeminiModel.live, voice: voice, systemInstruction: systemInstruction,
                resumptionHandle: resumptionHandle))
        self.socket = socket
        // A replaced socket can still have events on their way. Ignore those.
        socket.start { [weak self, weak socket] event in
            guard let self, let socket, socket === self.socket else { return }
            handle(event)
        }

        setupTimeoutTask = Task { [weak self, timing] in
            try? await Task.sleep(for: timing.setupTimeout)
            guard !Task.isCancelled else { return }
            self?.lostConnection()
        }
    }

    private func closeSocket() {
        for task in [reconnectTask, setupTimeoutTask, keepaliveTask, discardTask] { task?.cancel() }
        socket?.close()
        socket = nil
        receivedGoAway = false
        isSpeaking = false
        isDiscarding = false
    }

    private func fail(_ message: String) {
        Log.error(.liveSession, "Session failed: \(message)")
        closeSocket()
        resumptionHandle = nil
        // The reason first, so that it's there when the status changes.
        handlers.failed(message)
        status = .error
    }

    /// The connection broke, or never finished opening.
    private func lostConnection() {
        if hasConnected {
            reconnect()
        } else {
            fail("The voice tutor couldn't start. Try again in a moment.")
        }
    }

    private func reconnect() {
        guard reconnects < timing.maxReconnects else {
            fail("The voice tutor was disconnected.")
            return
        }
        closeSocket()
        // Back off, with some randomness so clients don't all return at once.
        let delay = timing.reconnectBase * pow(2, Double(reconnects)) * Double.random(in: 0.5..<1)
        reconnects += 1
        Log.info(.liveSession, "Reconnecting in \(delay) (attempt \(reconnects)/\(timing.maxReconnects))")
        status = .reconnecting
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.openSocket()
        }
    }

    /// Only needed when the microphone isn't sending. Silent audio keeps the Gemini session awake as well as the connection.
    private func startKeepalive() {
        let silence = LiveRequest.audio(base64: Data(count: 320).base64EncodedString())
        keepaliveTask = Task { [weak self, timing] in
            while true {
                try? await Task.sleep(for: timing.keepalive)
                guard !Task.isCancelled, let self else { return }
                if !hasSentAudio { socket?.send(silence) }
                hasSentAudio = false
            }
        }
    }

    // MARK: - Sending

    /// Send microphone audio: base64 16 kHz mono 16-bit PCM.
    public func sendAudio(base64: String) {
        hasSentAudio = true
        send(LiveRequest.audio(base64: base64))
    }

    /// Say something to the model.
    public func sendText(_ text: String) {
        send(LiveRequest.text(text, expectsReply: true))
        limitDiscarding()
    }

    /// The microphone was turned off. Has the server answer what it heard right away,
    /// rather than wait for silence that isn't coming.
    public func endAudio() {
        send(LiveRequest.audioEnd)
        limitDiscarding()
    }

    /// Give the model more to go on, without asking for a reply.
    public func sendContext(_ text: String) {
        send(LiveRequest.text(text, expectsReply: false))
    }

    // MARK: - Moving on

    /// Skip the rest of what the model is saying, because the conversation has moved on.
    /// Emptying the speaker isn't enough: the server is still sending that turn, and it
    /// would play on top of whatever comes next.
    ///
    /// Ends when the server says the turn is over. `evenIfNotStarted` is for a turn that
    /// has been asked for and hasn't begun.
    public func discardTurn(evenIfNotStarted: Bool = false) {
        guard isSpeaking || evenIfNotStarted else { return }
        isDiscarding = true
    }

    /// Now that a reply is due, don't risk skipping that too.
    private func limitDiscarding() {
        guard isDiscarding else { return }
        discardTask?.cancel()
        discardTask = Task { [weak self, timing] in
            try? await Task.sleep(for: timing.discardLimit)
            guard !Task.isCancelled else { return }
            self?.stopDiscarding()
        }
    }

    private func stopDiscarding() {
        discardTask?.cancel()
        isDiscarding = false
        isSpeaking = false
    }

    private func send(_ message: String) {
        guard status == .connected else { return }
        socket?.send(message)
    }

    // MARK: - Receiving

    private func handle(_ event: LiveSocket.Event) {
        switch event {
        case .message(let data):
            LiveEvent.parse(data).forEach(handle)
        case .closed(let code, let reason):
            Log.info(.liveSession, "Socket closed (\(code.rawValue)) \(reason ?? "")")
            if !hasConnected, code == .invalidFramePayloadData, voice != Self.backupVoice,
               reason?.localizedCaseInsensitiveContains("api key") != true {
                // Most likely a voice this model doesn't have. Any voice is better than none.
                Log.error(.liveSession, "Trying without \(voice)")
                voice = Self.backupVoice
                openSocket()
            } else if !hasConnected {
                // Refused, usually because of the key. Trying again wouldn't help.
                fail(reason.flatMap { $0.isEmpty ? nil : $0 }
                    ?? "The voice tutor couldn't start. Try again in a moment.")
            } else if code == .normalClosure, !receivedGoAway {
                // Closed without warning: the server ended an idle session.
                closeSocket()
                status = .idle
            } else {
                // Turned away while reconnecting, so the handle may be no good any more.
                if status == .connecting { resumptionHandle = nil }
                reconnect()
            }
        case .failed(let message):
            Log.error(.liveSession, "Connection dropped: \(message)")
            lostConnection()
        }
    }

    private func handle(_ event: LiveEvent) {
        switch event {
        case .ready:
            setupTimeoutTask?.cancel()
            reconnects = 0
            hasConnected = true
            startKeepalive()
            status = .connected
        case .goAway:
            // The close that follows starts the reconnect.
            receivedGoAway = true
        case .resumable(let handle):
            resumptionHandle = handle
        case .audio(let audio):
            guard !isDiscarding else { return }
            if !isSpeaking {
                isSpeaking = true
                handlers.speechStarted()
            }
            handlers.speech(audio)
        case .turnComplete:
            if isDiscarding { return stopDiscarding() }
            isSpeaking = false
            handlers.turnCompleted()
        case .interrupted:
            if isDiscarding { return stopDiscarding() }
            isSpeaking = false
            handlers.interrupted()
        }
    }

    /// Tell the session the model has finished being heard. The server's own signal
    /// sometimes never comes, and the next turn needs to count as new.
    public func finishTurn() {
        isSpeaking = false
    }
}
