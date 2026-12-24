import Foundation
import Synchronization

/// Answers HTTP requests in place of the network. Each session gets its own answer,
/// so tests can run at the same time.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    struct Stub {
        var status: Int
        var body: String
        /// The answer never ends, like one that's still being written.
        var staysOpen = false
        var request: URLRequest?
    }

    private static let header = "X-Stub"
    private static let stubs = Mutex<[String: Stub]>([:])

    /// A session that always answers with `status` and `body`.
    static func session(status: Int = 200, body: String, staysOpen: Bool = false) -> (session: URLSession, id: String) {
        let id = UUID().uuidString
        stubs.withLock { $0[id] = Stub(status: status, body: body, staysOpen: staysOpen) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        configuration.httpAdditionalHeaders = [header: id]
        return (URLSession(configuration: configuration), id)
    }

    static func request(_ id: String) -> URLRequest? { stubs.withLock { $0[id]?.request } }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let id = request.value(forHTTPHeaderField: Self.header) ?? ""
        let request = request
        let stub = Self.stubs.withLock { stubs in
            stubs[id]?.request = request
            return stubs[id]
        }
        guard let stub, let url = request.url,
              let response = HTTPURLResponse(
                url: url, statusCode: stub.status, httpVersion: nil,
                // Without a type, the start of an answer is held back to work it out.
                headerFields: ["Content-Type": "application/json"])
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(stub.body.utf8))
        if !stub.staysOpen { client?.urlProtocolDidFinishLoading(self) }
    }

    override func stopLoading() {}
}
