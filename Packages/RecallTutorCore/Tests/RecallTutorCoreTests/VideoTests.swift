import AVFoundation
import Foundation
import Synchronization
import Testing
@testable import RecallTutorCore

struct VideoTests {
    private let folder: URL

    init() throws {
        folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// A black video.
    private func scene(seconds: Double) async throws -> URL {
        let url = folder.appending(path: "\(UUID().uuidString).mp4")
        let writer = try AVAssetWriter(url: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 128,
        ])
        let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<Int(seconds * 10) {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 64, 128, kCVPixelFormatType_32BGRA, nil, &buffer)
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            frames.append(try #require(buffer), withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(seconds: seconds, preferredTimescale: 600))
        await writer.finishWriting()
        return url
    }

    private func narration(seconds: Double) throws -> URL {
        let url = folder.appending(path: "voice.wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(seconds * 24_000)))
        buffer.frameLength = buffer.frameCapacity
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
        return url
    }

    @Test(arguments: [1.0, 3.0])
    func joinsScenesAndFitsTheNarration(narrationSeconds: Double) async throws {
        let output = folder.appending(path: "out.mp4")
        try await VideoEditor.assemble(
            scenes: [scene(seconds: 1), scene(seconds: 1)], narration: narration(seconds: narrationSeconds), into: output)
        let video = AVURLAsset(url: output)
        #expect(abs(try await video.load(.duration).seconds - 2) < 0.15)
        #expect(try await video.loadTracks(withMediaType: .audio).count == 1)
        #expect(try await video.loadTracks(withMediaType: .video).count == 1)
    }

    @Test func needsAScene() async throws {
        let voice = try narration(seconds: 1), output = folder.appending(path: "out.mp4")
        await #expect(throws: VideoEditor.EditError.self) {
            try await VideoEditor.assemble(scenes: [], narration: voice, into: output)
        }
    }

    @Test func rendersEveryScene() async throws {
        let film = try Data(contentsOf: try await scene(seconds: 1))
        let body = #"{"id":"x","status":"completed","steps":[{"type":"model_output","content":[{"type":"video","data":"\#(film.base64EncodedString())"}]}]}"#
        var renderer = SceneRenderer(
            client: GeminiClient(apiKey: "k", session: StubURLProtocol.session(body: body).session), folder: folder)
        renderer.timing.pollInterval = .milliseconds(1)
        let prompts = ["One", "Two", "Three", "Four", "Five"]

        let progress = Mutex<[Double]>([])
        let atOnce = try await renderer.renderAtOnce(prompts, firstFrame: nil) { value in
            progress.withLock { $0.append(value) }
        }
        #expect(atOnce.map(\.lastPathComponent) == (0..<5).map { "scene-\($0).mp4" })
        #expect(progress.withLock { $0 } == [0, 0.2, 0.4, 0.6, 0.8, 1])

        let inSequence = try await renderer.renderInSequence(prompts, firstFrame: nil) { _ in }
        #expect(inSequence == atOnce)
        #expect(try await !VideoEditor.lastFrame(of: inSequence[0]).isEmpty)
    }

    @Test func givesUpEventually() async throws {
        let (session, _) = StubURLProtocol.session(body: #"{"id":"x","status":"in_progress"}"#)
        var renderer = SceneRenderer(client: GeminiClient(apiKey: "k", session: session), folder: folder)
        renderer.timing = .init(pollInterval: .milliseconds(1), maxPolls: 2)
        await #expect(throws: SceneRenderer.TimeoutError.self) {
            try await renderer.renderAtOnce(["One"], firstFrame: nil) { _ in }
        }
    }
}
