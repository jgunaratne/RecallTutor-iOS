import Foundation
import Testing
@testable import RecallTutorCore

struct LiveMessagesTests {
    @Test func setsUpTheCurrentModel() throws {
        let text = LiveRequest.setup(model: GeminiModel.live, voice: "Kore", systemInstruction: "Teach", resumptionHandle: "h")
        let object = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        let setup = try #require(object["setup"] as? [String: Any])
        #expect(setup["model"] as? String == "models/gemini-live-1")
        #expect((setup["sessionResumption"] as? [String: String]) == ["handle": "h"])
        #expect(text.contains("Kore") && text.contains("slidingWindow"))
        // Either of these is an error, or slows the model down.
        #expect(!text.contains("historyConfig") && !text.contains("thinking"))
    }

    @Test func readsSpeechAndTheEndOfATurnFromOneMessage() {
        let events = LiveEvent.parse(Data(#"{"serverContent":{"modelTurn":{"parts":[{"inlineData":{"mimeType":"audio/pcm;rate=24000","data":"AQIDBAUG"}}]},"turnComplete":true}}"#.utf8))
        #expect(events == [.audio(Data([1, 2, 3, 4, 5, 6])), .turnComplete])
    }

    /// Nothing may be lost or repeated where chunks of microphone audio meet.
    @Test(arguments: [16_000.0, 24_000, 44_100, 48_000])
    func resamplesTheMicrophone(rate: Double) {
        let second = [Float](repeating: 0.5, count: Int(rate))
        var whole = MicrophoneEncoder(inputRate: rate), pieces = whole
        let expected = whole.encode(second)
        var joined = Data()
        for start in stride(from: 0, to: second.count, by: 1_000) {
            joined += pieces.encode(second[start..<min(start + 1_000, second.count)])
        }
        #expect(joined == expected)
        #expect(abs(expected.count / 2 - 16_000) <= 1)
    }

    /// Louder than the model made it would be distorted.
    @Test func leavesTheVoiceAsItIs() {
        let loudest = Data([0xFF, 0x7F, 0x00, 0x80])
        #expect(SpeechSamples.decode(loudest) == [32_767.0 / 32_768, -1])
    }
}
