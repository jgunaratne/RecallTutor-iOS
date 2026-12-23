import Foundation

/// Has Gemini make the scenes of a video.
public struct SceneRenderer: Sendable {
    /// How long to wait for things. Tests shorten these.
    struct Timing {
        var pollInterval: Duration = .seconds(10)
        /// Ten minutes for a scene.
        var maxPolls = 60
    }

    public struct TimeoutError: LocalizedError {
        public var errorDescription: String? { "The video took too long to make. Try again." }
    }

    /// Enough to save a lot of time without running into the key's limits.
    private static let maxAtOnce = 3

    /// For a scene that Gemini declines to make, so that one doesn't cost the whole video.
    private static let plainScene = """
        A slow cinematic camera drift through an abstract, softly lit \
        landscape of light, color, and gentle shapes, evoking a calm \
        documentary mood. Ambient sound only. No people, no text, no dialogue.
        """

    let client: GeminiClient
    let folder: URL
    var timing = Timing()

    public init(client: GeminiClient, folder: URL) {
        self.client = client
        self.folder = folder
    }

    /// Each scene starts where the last one ended, so they have to be made one by one.
    /// - Parameter onProgress: Called with how much is done, from 0 to 1.
    public func renderInSequence(
        _ prompts: [String], firstFrame: Data?, onProgress: @Sendable (Double) async -> Void
    ) async throws -> [URL] {
        var scenes: [URL] = []
        var frame = firstFrame
        for (index, prompt) in prompts.enumerated() {
            await onProgress(Double(index) / Double(prompts.count))
            let scene = try await render(prompt, firstFrame: frame, index: index)
            scenes.append(scene)
            // Without it the next scene is just a cut.
            frame = index + 1 < prompts.count ? try? await VideoEditor.lastFrame(of: scene) : nil
        }
        return scenes
    }

    /// Every scene starts from the same picture, so several can be made at once. Faster,
    /// with visible cuts.
    /// - Parameter onProgress: Called with how much is done, from 0 to 1.
    public func renderAtOnce(
        _ prompts: [String], firstFrame: Data?, onProgress: @Sendable (Double) async -> Void
    ) async throws -> [URL] {
        try await withThrowingTaskGroup(of: (Int, URL).self) { group in
            var waiting = prompts.enumerated().makeIterator()
            func startNext() {
                guard let (index, prompt) = waiting.next() else { return }
                group.addTask { (index, try await render(prompt, firstFrame: firstFrame, index: index)) }
            }
            for _ in 0..<Self.maxAtOnce { startNext() }

            await onProgress(0)
            var scenes: [Int: URL] = [:]
            while let (index, scene) = try await group.next() {
                scenes[index] = scene
                await onProgress(Double(scenes.count) / Double(prompts.count))
                startNext()
            }
            return prompts.indices.compactMap { scenes[$0] }
        }
    }

    private func render(_ prompt: String, firstFrame: Data?, index: Int) async throws -> URL {
        let video: Data
        do {
            video = try await make(prompt, firstFrame: firstFrame)
        } catch AIError.blocked {
            Log.info(.video, "Scene \(index + 1) was blocked. Trying a plain one.")
            video = try await make(Self.plainScene, firstFrame: firstFrame)
        }
        let url = folder.appending(path: "scene-\(index).mp4")
        try video.write(to: url)
        return url
    }

    private func make(_ prompt: String, firstFrame: Data?) async throws -> Data {
        let id = try await client.startVideo(
            prompt: firstFrame == nil ? prompt : "Start the video from this image. \(prompt)",
            firstFrame: firstFrame, seconds: VideoLength.secondsPerScene)
        for _ in 0..<timing.maxPolls {
            try await Task.sleep(for: timing.pollInterval)
            do {
                if let video = try await client.video(id: id) { return video }
            } catch let error as URLError where error.code != .cancelled {
                // Expected after the app was suspended. Google carried on, so ask again.
                Log.info(.video, "Couldn't ask about a scene: \(error.localizedDescription)")
            }
        }
        throw TimeoutError()
    }
}
