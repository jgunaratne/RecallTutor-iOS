import Foundation
import Testing
@testable import RecallTutorCore

struct ReviewAccessTests {
    private static let code = "RECALL-ZVBWM-ESRAV-FCT5P-RSZ69"

    @Test(arguments: [
        (code, true), (code.lowercased(), true), (code.replacing("-", with: ""), true),
        ("AIza" + String(repeating: "x", count: 35), false), ("RECALL", false),
        (code + "-EXTRA", false), ("", false),
    ])
    func tellsCodesFromKeys(text: String, isCode: Bool) {
        #expect(ReviewAccess.isCode(text) == isCode)
    }

    @Test func swapsACodeForAKey() async throws {
        let (session, id) = StubURLProtocol.session(body: #"{"key":"secret"}"#)
        #expect(try await ReviewAccess(session: session).key(for: Self.code) == "secret")
        let sent = try #require(StubURLProtocol.request(id))
        #expect(sent.httpMethod == "POST")
        #expect(sent.url?.absoluteString == "https://gunaratne.com/recall-tutor/review")
    }

    @Test(arguments: [(403, true), (410, true), (429, true), (404, false), (500, false)])
    func saysWhenItsTheCode(status: Int, isAboutCode: Bool) async {
        let (session, _) = StubURLProtocol.session(status: status, body: "{}")
        let error = await #expect(throws: AIError.self) {
            try await ReviewAccess(session: session).key(for: Self.code)
        }
        if case .apiKey = error { #expect(isAboutCode) } else { #expect(!isAboutCode) }
    }
}
