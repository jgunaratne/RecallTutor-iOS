import Foundation

/// One WebSocket connection. Reports what happens to it on the main actor, in order.
@MainActor
final class LiveSocket {
    enum Event {
        case message(Data)
        case closed(URLSessionWebSocketTask.CloseCode, reason: String?)
        /// The connection broke without the server closing it.
        case failed(String)
    }

    private let session: URLSession
    private let task: URLSessionWebSocketTask
    private let firstMessage: String
    private var receiveTask: Task<Void, Never>?

    init(url: URL, apiKey: String, firstMessage: String) {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 3600
        session = URLSession(configuration: configuration)
        var request = URLRequest(url: url)
        // In a header rather than the URL, so the key can't end up in logged addresses.
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        task = session.webSocketTask(with: request)
        self.firstMessage = firstMessage
    }

    func start(onEvent: @escaping (Event) -> Void) {
        task.resume()
        // Queued by the system until the socket opens.
        send(firstMessage)
        receiveTask = Task { [task] in
            do {
                while true {
                    switch try await task.receive() {
                    case .string(let text): onEvent(.message(Data(text.utf8)))
                    case .data(let data): onEvent(.message(data))
                    @unknown default: break
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                // A close code means the server said goodbye. Otherwise the line dropped.
                if task.closeCode == .invalid {
                    onEvent(.failed(error.localizedDescription))
                } else {
                    let reason = task.closeReason.map { String(decoding: $0, as: UTF8.self) }
                    onEvent(.closed(task.closeCode, reason: reason))
                }
            }
        }
    }

    func send(_ message: String) {
        task.send(.string(message)) { error in
            // The receive loop hears about a broken connection too, and reports it.
            if let error { Log.error(.liveSession, "Send failed: \(error.localizedDescription)") }
        }
    }

    func close() {
        receiveTask?.cancel()
        task.cancel(with: .goingAway, reason: nil)
        session.invalidateAndCancel()
    }
}
