import Foundation
import Network

/// A WebSocket server on this machine that plays the part of Gemini Live.
@MainActor
final class LiveServer {
    /// The first message of each connection, in order.
    private(set) var setups: [String] = []
    /// Everything received after that.
    private(set) var messages: [String] = []
    /// Whether to answer the first message, as the real server does.
    var completesSetup = true

    private let listener: NWListener
    private var connection: NWConnection?

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        parameters.defaultProtocolStack.applicationProtocols.insert(NWProtocolWebSocket.Options(), at: 0)
        listener = try NWListener(using: parameters)
    }

    func start() async throws -> URL {
        listener.newConnectionHandler = { connection in
            MainActor.assumeIsolated { self.accept(connection) }
        }
        listener.start(queue: .main)
        while listener.port == nil || listener.port == 0 { try await Task.sleep(for: .milliseconds(10)) }
        return URL(string: "ws://127.0.0.1:\(listener.port!.rawValue)/live")!
    }

    func stop() {
        listener.cancel()
        connection?.cancel()
    }

    func send(_ text: String) {
        let context = NWConnection.ContentContext(
            identifier: "text", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
        connection?.send(content: Data(text.utf8), contentContext: context, completion: .idempotent)
    }

    func close(_ code: NWProtocolWebSocket.CloseCode, reason: String? = nil) {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .close)
        metadata.closeCode = code
        let context = NWConnection.ContentContext(identifier: "close", metadata: [metadata])
        connection?.send(content: reason.map { Data($0.utf8) }, contentContext: context, completion: .idempotent)
    }

    /// Break the connection without saying goodbye.
    func drop() { connection?.forceCancel() }

    private func accept(_ connection: NWConnection) {
        self.connection = connection
        connection.start(queue: .main)
        receive(from: connection, isFirst: true)
    }

    private func receive(from connection: NWConnection, isFirst: Bool) {
        connection.receiveMessage { data, _, _, error in
            MainActor.assumeIsolated {
                guard error == nil, let data, !data.isEmpty else { return }
                let text = String(decoding: data, as: UTF8.self)
                if isFirst {
                    self.setups.append(text)
                    if self.completesSetup { self.send(#"{"setupComplete":{}}"#) }
                } else {
                    self.messages.append(text)
                }
                self.receive(from: connection, isFirst: false)
            }
        }
    }
}
