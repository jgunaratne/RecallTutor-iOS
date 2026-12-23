import Foundation
import Testing
@testable import RecallTutorCore

/// Runs real conversations against a WebSocket server on this machine.
@MainActor @Suite(.serialized)
struct LiveSessionTests {
    private let server: LiveServer
    private var statuses: Recorder<LiveSessionStatus> = Recorder()
    private var failures: Recorder<String> = Recorder()

    private final class Recorder<Value> { var values: [Value] = [] }

    init() throws {
        server = try LiveServer()
    }

    private func session(_ change: (inout LiveSession.Timing) -> Void = { _ in }) async throws -> LiveSession {
        var timing = LiveSession.Timing()
        timing.reconnectBase = .milliseconds(20)
        change(&timing)
        let session = LiveSession(url: try await server.start(), timing: timing)
        session.handlers.statusChanged = { [statuses] in statuses.values.append($0) }
        session.handlers.failed = { [failures] in failures.values.append($0) }
        return session
    }

    /// Wait for something to become true, for up to five seconds.
    private func wait(
        for what: Comment, sourceLocation: SourceLocation = #_sourceLocation,
        until condition: () -> Bool
    ) async throws {
        for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition(), what, sourceLocation: sourceLocation)
    }

    @Test func holdsAConversation() async throws {
        let session = try await session()
        defer { session.disconnect(); server.stop() }
        var heard: [Data] = [], turnsStarted = 0, turnsCompleted = 0
        session.handlers.speechStarted = { turnsStarted += 1 }
        session.handlers.speech = { heard.append($0) }
        session.handlers.turnCompleted = { turnsCompleted += 1 }

        session.connect(apiKey: "k", voice: "Leda", systemInstruction: "Be kind")
        try await wait(for: "connected") { session.status == .connected }
        #expect(server.setups[0].contains("Leda") && server.setups[0].contains("Be kind"))

        session.sendText("Begin")
        session.sendContext("More")
        session.sendAudio(base64: "AAA=")
        try await wait(for: "three messages") { server.messages.count == 3 }

        let speech = #"{"serverContent":{"modelTurn":{"parts":[{"inlineData":{"mimeType":"audio/pcm","data":"AQIDBAUG"}}]}}}"#
        server.send(speech)
        server.send(speech)
        server.send(#"{"serverContent":{"turnComplete":true}}"#)
        try await wait(for: "the turn") { turnsCompleted == 1 }
        #expect(heard.count == 2 && turnsStarted == 1)

        session.disconnect()
        #expect(statuses.values == [.connecting, .connected, .idle])
        #expect(failures.values.isEmpty)
    }

    /// The server ends every socket after about an hour.
    @Test func carriesOnAfterGoAway() async throws {
        let session = try await session()
        defer { session.disconnect(); server.stop() }
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "connected") { session.status == .connected }

        server.send(#"{"sessionResumptionUpdate":{"newHandle":"handle-1","resumable":true}}"#)
        server.send(#"{"goAway":{}}"#)
        server.close(.protocolCode(.normalClosure))
        try await wait(for: "a second connection") { server.setups.count == 2 && session.status == .connected }
        #expect(!server.setups[0].contains("handle-1"))
        #expect(server.setups[1].contains("handle-1"))
        #expect(session.remembersConversation)
        #expect(statuses.values == [.connecting, .connected, .reconnecting, .connecting, .connected])
        #expect(failures.values.isEmpty)
    }

    /// A voice the model doesn't have shouldn't cost anyone the tutor.
    @Test func triesAPlainerVoiceWhenOneIsRefused() async throws {
        let session = try await session()
        defer { session.disconnect(); server.stop() }
        server.completesSetup = false
        session.connect(apiKey: "k", voice: "Fola", systemInstruction: "")
        try await wait(for: "the first setup") { server.setups.count == 1 }
        server.completesSetup = true
        server.close(.protocolCode(.invalidFramePayloadData), reason: "Unsupported voice")
        try await wait(for: "connected") { session.status == .connected }
        #expect(server.setups[1].contains("Puck") && session.voice == "Puck")
        #expect(failures.values.isEmpty)
    }

    private static let speech = #"{"serverContent":{"modelTurn":{"parts":[{"inlineData":{"mimeType":"audio/pcm","data":"AQIDBAUG"}}]}}}"#

    /// Turning the page while the tutor talks: the old card's speech is still on its way.
    @Test func skipsTheRestOfAnOldTurn() async throws {
        let session = try await session()
        defer { session.disconnect(); server.stop() }
        var chunks = 0, turnsStarted = 0
        session.handlers.speech = { _ in chunks += 1 }
        session.handlers.speechStarted = { turnsStarted += 1 }
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "connected") { session.status == .connected }

        server.send(Self.speech)
        try await wait(for: "the first turn") { chunks == 1 }
        session.discardTurn()
        session.sendText("The next card")
        server.send(Self.speech)
        server.send(#"{"serverContent":{"interrupted":true}}"#)
        server.send(Self.speech)
        try await wait(for: "the second turn") { turnsStarted == 2 }
        #expect(chunks == 2)
    }

    /// A turn that's over needs no skipping, and the next one must be heard.
    @Test func hearsTheNextTurnWhenNothingWasLeft() async throws {
        let session = try await session()
        defer { session.disconnect(); server.stop() }
        var chunks = 0, turnsCompleted = 0
        session.handlers.speech = { _ in chunks += 1 }
        session.handlers.turnCompleted = { turnsCompleted += 1 }
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "connected") { session.status == .connected }

        server.send(Self.speech)
        server.send(#"{"serverContent":{"turnComplete":true}}"#)
        try await wait(for: "the first turn") { turnsCompleted == 1 }
        session.discardTurn()
        session.sendText("The next card")
        server.send(Self.speech)
        try await wait(for: "the second turn") { chunks == 2 }
    }

    /// If the server never says the old turn ended, the tutor mustn't stay silent.
    @Test func stopsSkippingAfterAWhile() async throws {
        let session = try await session { $0.discardLimit = .milliseconds(50) }
        defer { session.disconnect(); server.stop() }
        var chunks = 0, turnsStarted = 0
        session.handlers.speech = { _ in chunks += 1 }
        session.handlers.speechStarted = { turnsStarted += 1 }
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "connected") { session.status == .connected }

        server.send(Self.speech)
        try await wait(for: "the first turn") { chunks == 1 }
        session.discardTurn()
        session.endAudio()
        try await wait(for: "the end of the audio") { server.messages.last?.contains("audioStreamEnd") == true }
        try await Task.sleep(for: .milliseconds(200))
        server.send(Self.speech)
        try await wait(for: "the second turn") { turnsStarted == 2 }
    }

    @Test func reconnectsAfterAnUnexpectedClose() async throws {
        let session = try await session()
        defer { session.disconnect(); server.stop() }
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "connected") { session.status == .connected }
        server.close(.protocolCode(.goingAway))
        try await wait(for: "a second connection") { server.setups.count == 2 && session.status == .connected }
        #expect(!statuses.values.contains(.error))
    }

    @Test func reconnectsWhenTheNetworkDrops() async throws {
        let session = try await session()
        defer { session.disconnect(); server.stop() }
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "connected") { session.status == .connected }
        server.send(#"{"sessionResumptionUpdate":{"newHandle":"handle-1","resumable":true}}"#)
        try await Task.sleep(for: .milliseconds(50))
        server.drop()
        try await wait(for: "a second connection") { server.setups.count == 2 && session.status == .connected }
        #expect(server.setups[1].contains("handle-1"))
        #expect(!statuses.values.contains(.error))
    }

    /// Hanging up has to work at any moment, including while reconnecting.
    @Test func hangingUpStopsReconnecting() async throws {
        let session = try await session { $0.reconnectBase = .milliseconds(200) }
        defer { server.stop() }
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "connected") { session.status == .connected }
        server.close(.protocolCode(.goingAway))
        try await wait(for: "reconnecting") { session.status == .reconnecting }
        session.disconnect()
        try await Task.sleep(for: .milliseconds(400))
        #expect(session.status == .idle)
        #expect(server.setups.count == 1)
    }

    @Test func aNormalCloseEndsTheConversation() async throws {
        let session = try await session()
        defer { session.disconnect(); server.stop() }
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "connected") { session.status == .connected }
        server.close(.protocolCode(.normalClosure))
        try await wait(for: "idle") { session.status == .idle }
        #expect(server.setups.count == 1)
        #expect(failures.values.isEmpty)
    }

    @Test func givesUpWhenSetupNeverCompletes() async throws {
        let session = try await session { $0.setupTimeout = .milliseconds(100) }
        defer { session.disconnect(); server.stop() }
        server.completesSetup = false
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "error") { session.status == .error }
        #expect(failures.values == ["The voice tutor couldn\'t start. Try again in a moment."])
    }

    @Test func aRefusedConnectionFailsStraightAway() async throws {
        let session = try await session()
        defer { session.disconnect(); server.stop() }
        server.completesSetup = false
        session.connect(apiKey: "bad", voice: "Puck", systemInstruction: "")
        try await wait(for: "a connection") { server.setups.count == 1 }
        server.close(.protocolCode(.policyViolation), reason: "API key not valid.")
        try await wait(for: "error") { session.status == .error }
        #expect(failures.values == ["API key not valid."])
        #expect(server.setups.count == 1)
    }

    @Test func stopsReconnectingEventually() async throws {
        let session = try await session { $0.maxReconnects = 0 }
        defer { session.disconnect(); server.stop() }
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "connected") { session.status == .connected }
        server.close(.protocolCode(.goingAway))
        try await wait(for: "error") { session.status == .error }
        #expect(failures.values.count == 1)
    }

    @Test func staysAwakeWhenNobodySpeaks() async throws {
        let session = try await session { $0.keepalive = .milliseconds(20) }
        defer { session.disconnect(); server.stop() }
        session.connect(apiKey: "k", voice: "Puck", systemInstruction: "")
        try await wait(for: "silent audio") { server.messages.count >= 2 }
        #expect(server.messages.allSatisfy { $0.contains("realtimeInput") })
    }
}
