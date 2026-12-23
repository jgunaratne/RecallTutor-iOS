import Foundation
import RecallTutorCore

/// Makes a short narrated video about a lecture.
struct VideoMaker: Sendable {
    struct Request: Sendable {
        var cards: [String]
        var length: VideoLength
        /// Make scenes at the same time, with visible cuts between them.
        var isFast: Bool
        /// A JPEG that the video starts from.
        var firstFrame: Data?
    }

    enum Step: Equatable {
        case writing
        /// How much is done, from 0 to 1.
        case filming(progress: Double)
        case assembling
    }

    private static let folderPrefix = "lecture_video_"

    let client: GeminiClient

    /// - Returns: The file with the video. The same request gets the same file.
    func make(_ request: Request, onStep: @escaping @MainActor @Sendable (Step) -> Void) async throws -> URL {
        let finished = VideoCache.url(for: request)
        if FileManager.default.fileExists(atPath: finished.path) { return finished }

        // Scenes are made at Google, so the work goes on if iOS suspends the app after all.
        let backgroundTime = await BackgroundTime(for: "LectureVideo")
        let folder = try Self.makeFolder()
        do {
            try await make(request, in: folder, as: finished, onStep: onStep)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            await backgroundTime.end()
            throw error
        }
        try? FileManager.default.removeItem(at: folder)
        await backgroundTime.end()
        return finished
    }

    private func make(
        _ request: Request, in folder: URL, as finished: URL, onStep: @escaping @MainActor @Sendable (Step) -> Void
    ) async throws {
        await onStep(.writing)
        let script = try await TutorAI(client: client).videoScript(for: request.cards, length: request.length)

        // The narration doesn't have to wait for the scenes.
        async let narration = narrate(script.narration, in: folder)
        let scenes = try await film(script.scenePrompts, for: request, in: folder) {
            await onStep(.filming(progress: $0))
        }
        let voice = try await narration

        await onStep(.assembling)
        let assembled = folder.appending(path: "video.mp4")
        try await VideoEditor.assemble(scenes: scenes, narration: voice, into: assembled)
        try? FileManager.default.removeItem(at: finished)
        try FileManager.default.moveItem(at: assembled, to: finished)
    }

    private func film(
        _ prompts: [String], for request: Request, in folder: URL, onProgress: @Sendable (Double) async -> Void
    ) async throws -> [URL] {
        let renderer = SceneRenderer(client: client, folder: folder)
        let prompts = Array(prompts.prefix(request.length.sceneCount))
        return if request.isFast {
            try await renderer.renderAtOnce(prompts, firstFrame: request.firstFrame, onProgress: onProgress)
        } else {
            try await renderer.renderInSequence(prompts, firstFrame: request.firstFrame, onProgress: onProgress)
        }
    }

    private func narrate(_ text: String, in folder: URL) async throws -> URL {
        let wav = try await client.speech(text, voice: "Kore", style: "warm, clear documentary narrator")
        let url = folder.appending(path: "narration.wav")
        try wav.write(to: url)
        return url
    }

    /// A folder to work in. Also removes any left behind when the app was closed halfway.
    private static func makeFolder() throws -> URL {
        let files = FileManager.default, parent = files.temporaryDirectory
        for item in (try? files.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? []
        where item.lastPathComponent.hasPrefix(folderPrefix) {
            try? files.removeItem(at: item)
        }
        let folder = parent.appending(path: folderPrefix + UUID().uuidString)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
