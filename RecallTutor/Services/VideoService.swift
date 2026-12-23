import AVFoundation
import CryptoKit
import Foundation
import RecallTutorCore
import UIKit

/// Generates short educational videos (30 s / 1 min / 3 min) from lecture content.
///
/// Pipeline: Gemini script → N× 10 s Gemini Omni scenes (chained) → concatenate → TTS → mux.
enum VideoService {

    // MARK: - Types

    enum Status: Equatable {
        case preparingScript
        case generatingSegment(current: Int, total: Int, poll: Int, maxPolls: Int)
        case concatenating
        case generatingVoiceover
        case muxing
        case complete
        case error(String)

        var isDismissable: Bool {
            switch self {
            case .error, .complete: true
            default: false
            }
        }
    }

    enum VideoError: LocalizedError {
        case timeout(segment: Int)
        case exportFailed(String)
        case scriptGenerationFailed

        var errorDescription: String? {
            switch self {
            case .timeout(let seg): "Segment \(seg + 1) generation timed out"
            case .exportFailed(let msg): "Video export failed: \(msg)"
            case .scriptGenerationFailed: "Failed to generate narration script"
            }
        }
    }

    /// User-selectable clip length. Scenes are a fixed 10 s, so each
    /// option maps to a segment count; narration pacing scales with it.
    enum ClipLength: String, CaseIterable, Identifiable {
        case thirtySeconds
        case oneMinute
        case threeMinutes

        var id: String { rawValue }

        var label: String {
            switch self {
            case .thirtySeconds: "30 second video"
            case .oneMinute: "1 minute video"
            case .threeMinutes: "3 minute video"
            }
        }

        var segmentCount: Int {
            switch self {
            case .thirtySeconds: 3
            case .oneMinute: 6
            case .threeMinutes: 18
            }
        }

        var seconds: Int { segmentCount * VideoService.segmentDuration }

        /// Slightly under natural speech rate (~140 wpm) so the voiceover
        /// lands inside the video; mux time-scales any small overrun.
        var narrationWords: Int { seconds * 140 / 60 }
    }

    /// JSON response from Gemini for the narration + scene prompts.
    struct VideoScript: Codable {
        let narrationScript: String
        let scenes: [Scene]

        struct Scene: Codable {
            let prompt: String
        }
    }

    // MARK: - Constants

    fileprivate static let segmentDuration = 10  // seconds (Omni does 3 to 15)
    private static let pollInterval: Duration = .seconds(10)
    private static let maxPollsPerSegment = 60  // 10 min max per segment
    /// Ceiling on simultaneous scenes in fast mode — enough to cut the
    /// wall clock substantially without tripping per-project rate limits.
    private static let maxConcurrentSegments = 3

    // MARK: - Main entry point

    /// Generate an educational video of the chosen length from lecture cards.
    ///
    /// - Parameters:
    ///   - cards: The lecture card text array (from CardSplitter).
    ///   - length: Requested clip length (drives segment count + narration).
    ///   - referenceImage: The card illustration to seed the first segment (optional).
    ///   - fastGeneration: Skip frame chaining and render scenes concurrently.
    ///     Much quicker, but scenes no longer flow into one another.
    ///   - onStatus: Progress callback (fires on MainActor).
    /// - Returns: Local file URL of the final .mp4 with voiceover.
    static func generateFullVideo(
        cards: [String],
        length: ClipLength,
        referenceImage: UIImage? = nil,
        fastGeneration: Bool = false,
        onStatus: @MainActor @Sendable @escaping (Status) -> Void
    ) async throws -> URL {
        let client = await AISettings.shared.client

        // Keep running while minimized for as long as iOS allows. When the
        // grant expires the app suspends (Google keeps rendering)
        // and polling resumes where it left off on foreground.
        let bgTask = await MainActor.run { BackgroundTaskGuard(name: "LectureVideoGeneration") }
        defer { bgTask.end() }

        // Same lecture + length → same video; serve the cached render instantly.
        let cachedURL = cacheURL(for: cards, length: length, fastGeneration: fastGeneration)
        if FileManager.default.fileExists(atPath: cachedURL.path) {
            Log.info(.video, "Cache hit: \(cachedURL.lastPathComponent)")
            await onStatus(.complete)
            return cachedURL
        }

        // Sweep work dirs orphaned by runs the process didn't survive
        // (app killed mid-generation) — in-process failures clean up after
        // themselves, but nothing else does.
        let tmpRoot = FileManager.default.temporaryDirectory
        if let leftovers = try? FileManager.default.contentsOfDirectory(at: tmpRoot, includingPropertiesForKeys: nil) {
            for item in leftovers where item.lastPathComponent.hasPrefix("lecture_video_") {
                try? FileManager.default.removeItem(at: item)
            }
        }

        let tempDir = tmpRoot
            .appendingPathComponent("lecture_video_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        do {
            // ── Step 1: Generate narration script + scene prompts ──────────
            await onStatus(.preparingScript)
            let script = try await generateScript(cards: cards, length: length, client: client)

            // ── Step 2: Generate the scenes ───────────────────────────────
            let scenes = Array(script.scenes.prefix(length.segmentCount))
            let segmentURLs = try await (
                fastGeneration
                    ? generateSegmentsConcurrently(
                        scenes: scenes,
                        referenceImage: referenceImage,
                        totalSegments: length.segmentCount,
                        outputDir: tempDir,
                        client: client,
                        onStatus: onStatus
                    )
                    : generateSegmentsChained(
                        scenes: scenes,
                        referenceImage: referenceImage,
                        totalSegments: length.segmentCount,
                        outputDir: tempDir,
                        client: client,
                        onStatus: onStatus
                    )
            )

            try Task.checkCancellation()

            // ── Step 3: Concatenate all segments ───────────────────────────
            await onStatus(.concatenating)
            let joinedVideoURL = try await concatenateSegments(segmentURLs, outputDir: tempDir)

            // ── Step 4: Generate TTS voiceover ─────────────────────────────
            await onStatus(.generatingVoiceover)
            let audioURL = try await generateVoiceover(
                script: script.narrationScript,
                client: client,
                outputDir: tempDir
            )

            // ── Step 5: Mux video + audio ──────────────────────────────────
            await onStatus(.muxing)
            let finalURL = try await muxVideoAndAudio(
                videoURL: joinedVideoURL,
                audioURL: audioURL,
                outputDir: tempDir
            )

            // Promote the finished video into the cache, then drop the
            // segments and intermediates.
            try? FileManager.default.removeItem(at: cachedURL)
            try FileManager.default.moveItem(at: finalURL, to: cachedURL)
            try? FileManager.default.removeItem(at: tempDir)

            await onStatus(.complete)
            return cachedURL
        } catch {
            try? FileManager.default.removeItem(at: tempDir)
            throw error
        }
    }

    // MARK: - Background execution

    /// Holds a UIKit background-task grant for the duration of a generation
    /// so minimizing the app doesn't immediately freeze the pipeline. If the
    /// grant expires we end it cleanly (required, or iOS kills the app) and
    /// let normal suspension take over — polling resumes on foreground.
    private final class BackgroundTaskGuard: @unchecked Sendable {
        private var id: UIBackgroundTaskIdentifier = .invalid
        private let lock = NSLock()

        @MainActor
        init(name: String) {
            id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
                self?.end()
            }
        }

        func end() {
            lock.lock()
            let current = id
            id = .invalid
            lock.unlock()
            guard current != .invalid else { return }
            Task { @MainActor in
                UIApplication.shared.endBackgroundTask(current)
            }
        }
    }

    // MARK: - Cache

    /// Whether a finished video for this lecture + length is already cached.
    static func hasCachedVideo(
        for cards: [String],
        length: ClipLength,
        fastGeneration: Bool = false
    ) -> Bool {
        FileManager.default.fileExists(
            atPath: cacheURL(for: cards, length: length, fastGeneration: fastGeneration).path
        )
    }

    /// Stable per-lecture cache location, keyed by a hash of the card text,
    /// the clip length, and the generation mode (a 30 s and a 3 min render
    /// coexist, as do the chained and fast renders of the same lecture —
    /// they look different, so they must not share a file).
    /// Lives in Caches so the system can reclaim it under storage pressure.
    private static func cacheURL(
        for cards: [String],
        length: ClipLength,
        fastGeneration: Bool
    ) -> URL {
        let digest = SHA256.hash(data: Data(cards.joined(separator: "\n").utf8))
        let hash = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LectureVideos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suffix = fastGeneration ? "_fast" : ""
        return dir.appendingPathComponent("lecture_\(hash)_\(length.seconds)s\(suffix).mp4")
    }

    // MARK: - Step 1: Script generation

    /// Use Gemini to create a narration script + per-segment scene descriptions.
    private static func generateScript(cards: [String], length: ClipLength, client: GeminiClient) async throws -> VideoScript {
        let lectureContent = cards.joined(separator: "\n\n")
        let summary = String(lectureContent.prefix(3000))

        let prompt = """
        You are creating a \(length.seconds)-second educational video. Given the lecture content below, create:

        1. A narration script of AT MOST \(length.narrationWords) words, paced to finish within \
        \(length.seconds) seconds of natural speech — it must not run over. \
        It should be engaging, clear, and educational — like a documentary narrator.

        2. Exactly \(length.segmentCount) scene descriptions for \(segmentDuration)-second video segments. Each scene \
        should visually illustrate part of the narration with cinematic motion. \
        Describe camera movements, subjects, and visual style. The scenes must be purely \
        visual with ambient sound only: no dialogue, speech, singing, or quoted text, and \
        no on-screen text or labels. Keep imagery symbolic and family-friendly — avoid \
        violence, weapons, suffering, and identifiable real or historical people (use \
        anonymous, stylized figures instead) so the scenes pass video safety filters.

        Lecture content:
        \(summary)
        """

        let schema = """
            {
              "type": "object",
              "properties": {
                "narrationScript": {"type": "string", "description": "The full narration text"},
                "scenes": {
                  "type": "array",
                  "minItems": \(length.segmentCount),
                  "maxItems": \(length.segmentCount),
                  "items": {
                    "type": "object",
                    "properties": {"prompt": {"type": "string", "description": "The scene description"}},
                    "required": ["prompt"]
                  }
                }
              },
              "required": ["narrationScript", "scenes"]
            }
            """
        let text = try await client.generate(GenerationRequest(prompt: prompt, schema: schema))
        guard let script = try? JSONDecoder().decode(VideoScript.self, from: Data(text.utf8)), !script.scenes.isEmpty else {
            Log.error(.video, "The script didn't decode: \(text.prefix(500))")
            throw VideoError.scriptGenerationFailed
        }
        return script
    }

    // MARK: - Step 2: Segment generation strategies

    /// Default path: each segment is seeded with the last frame of the one
    /// before it, so the scenes flow into one another. Necessarily serial.
    private static func generateSegmentsChained(
        scenes: [VideoScript.Scene],
        referenceImage: UIImage?,
        totalSegments: Int,
        outputDir: URL,
        client: GeminiClient,
        onStatus: @MainActor @Sendable @escaping (Status) -> Void
    ) async throws -> [URL] {
        var segmentURLs: [URL] = []
        var seedJPEG = referenceImage?.jpegData(compressionQuality: 0.85)

        for (i, scene) in scenes.enumerated() {
            try Task.checkCancellation()

            let segmentURL = try await generateSegmentWithSafeRetry(
                prompt: scene.prompt,
                referenceJPEG: seedJPEG,
                segmentIndex: i,
                outputDir: outputDir,
                client: client,
                onPoll: { poll in
                    await MainActor.run {
                        onStatus(.generatingSegment(
                            current: i + 1, total: totalSegments,
                            poll: poll, maxPolls: Self.maxPollsPerSegment
                        ))
                    }
                }
            )
            segmentURLs.append(segmentURL)

            // Extract last frame for chaining to next segment
            if i < scenes.count - 1 {
                seedJPEG = (try? await extractLastFrame(from: segmentURL))?
                    .jpegData(compressionQuality: 0.85)
                if seedJPEG == nil {
                    Log.info(.video, "Warning: couldn't extract last frame for segment \(i), next segment won't be chained")
                }
            }
        }
        return segmentURLs
    }

    /// Fast path ("Enable fast generation"): without the frame hand-off the
    /// scenes are independent, so they render at the same time instead of
    /// one after another. Every segment is seeded with the same card
    /// illustration to hold a common look — but the cuts between scenes are
    /// visible, which is the consistency the toggle trades away.
    /// Concurrency is capped so a 3-minute lecture doesn't start 18 scenes
    /// at once and trip rate limits.
    private static func generateSegmentsConcurrently(
        scenes: [VideoScript.Scene],
        referenceImage: UIImage?,
        totalSegments: Int,
        outputDir: URL,
        client: GeminiClient,
        onStatus: @MainActor @Sendable @escaping (Status) -> Void
    ) async throws -> [URL] {
        let seedJPEG = referenceImage?.jpegData(compressionQuality: 0.85)
        let progress = SegmentProgress(total: totalSegments, onStatus: onStatus)
        await progress.report()

        var results: [Int: URL] = [:]

        try await withThrowingTaskGroup(of: (Int, URL).self) { group in
            var nextScene = 0

            func addTask(for index: Int) {
                let prompt = scenes[index].prompt
                group.addTask {
                    let url = try await generateSegmentWithSafeRetry(
                        prompt: prompt,
                        referenceJPEG: seedJPEG,
                        segmentIndex: index,
                        outputDir: outputDir,
                        client: client,
                        onPoll: { poll in await progress.record(segment: index, poll: poll) }
                    )
                    return (index, url)
                }
            }

            while nextScene < min(maxConcurrentSegments, scenes.count) {
                addTask(for: nextScene)
                nextScene += 1
            }

            while let (index, url) = try await group.next() {
                results[index] = url
                await progress.completeOne()
                if nextScene < scenes.count {
                    addTask(for: nextScene)
                    nextScene += 1
                }
            }
        }

        // Task completion order is arbitrary; the film is not.
        return results.keys.sorted().compactMap { results[$0] }
    }

    /// Runs one segment, falling back to a deliberately safe abstract prompt
    /// if the scene trips the content filter, so a single rejected scene
    /// doesn't sink the whole run.
    private static func generateSegmentWithSafeRetry(
        prompt: String,
        referenceJPEG: Data?,
        segmentIndex: Int,
        outputDir: URL,
        client: GeminiClient,
        onPoll: @Sendable @escaping (Int) async -> Void
    ) async throws -> URL {
        do {
            return try await generateSingleSegment(
                prompt: prompt,
                referenceJPEG: referenceJPEG,
                segmentIndex: segmentIndex,
                outputDir: outputDir,
                client: client,
                onPoll: onPoll
            )
        } catch AIError.blocked {
            Log.info(.video, "Scene \(segmentIndex + 1) was blocked. Trying a plain one.")
            return try await generateSingleSegment(
                prompt: """
                A slow cinematic camera drift through an abstract, softly lit \
                landscape of light, color, and gentle shapes, evoking a calm \
                documentary mood. Ambient sound only. No people, no text, no dialogue.
                """,
                referenceJPEG: referenceJPEG,
                segmentIndex: segmentIndex,
                outputDir: outputDir,
                client: client,
                onPoll: onPoll
            )
        }
    }

    /// Aggregates progress across concurrently rendering segments — the
    /// per-segment callbacks would otherwise fight over the status line.
    private actor SegmentProgress {
        private let total: Int
        private let onStatus: @MainActor @Sendable (Status) -> Void
        private var completed = 0
        private var polls: [Int: Int] = [:]

        init(total: Int, onStatus: @escaping @MainActor @Sendable (Status) -> Void) {
            self.total = total
            self.onStatus = onStatus
        }

        func record(segment: Int, poll: Int) async {
            polls[segment] = poll
            await report()
        }

        func completeOne() async {
            completed += 1
            await report()
        }

        func report() async {
            // Scenes finish out of order, so report how many are done
            // rather than pretending there's a single current scene.
            let shown = min(completed + 1, total)
            let furthestPoll = polls.values.max() ?? 0
            let callback = onStatus
            let maxPolls = VideoService.maxPollsPerSegment
            await MainActor.run {
                callback(.generatingSegment(
                    current: shown, total: total,
                    poll: furthestPoll, maxPolls: maxPolls
                ))
            }
        }
    }

    // MARK: - Single scene

    private static func generateSingleSegment(
        prompt: String,
        referenceJPEG: Data?,
        segmentIndex: Int,
        outputDir: URL,
        client: GeminiClient,
        onPoll: @Sendable @escaping (Int) async -> Void
    ) async throws -> URL {
        await onPoll(0)
        let id = try await client.startVideo(
            prompt: referenceJPEG == nil ? prompt : "Start the video from this image. \(prompt)",
            firstFrame: referenceJPEG, seconds: segmentDuration)

        for poll in 1...maxPollsPerSegment {
            try await Task.sleep(for: pollInterval)
            await onPoll(poll)
            do {
                guard let video = try await client.video(id: id) else { continue }
                let url = outputDir.appendingPathComponent("segment_\(segmentIndex).mp4")
                try video.write(to: url)
                return url
            } catch let error as URLError where error.code != .cancelled {
                // Expected when the app was suspended while waiting. Ask again.
                Log.info(.video, "Couldn't ask about scene \(segmentIndex + 1): \(error.localizedDescription)")
            }
        }
        throw VideoError.timeout(segment: segmentIndex)
    }

    // MARK: - Step 2b: Extract last frame for chaining

    /// Extract the last frame from a video segment for chaining.
    private static func extractLastFrame(from videoURL: URL) async throws -> UIImage {
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceAfter = .zero
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.2, preferredTimescale: 600)

        // Request the very last frame
        let lastTime = CMTimeSubtract(duration, CMTime(seconds: 0.05, preferredTimescale: 600))
        let (cgImage, _) = try await generator.image(at: lastTime)
        return UIImage(cgImage: cgImage)
    }

    // MARK: - Step 3: Concatenate segments

    /// Stitch all segment videos into one continuous video.
    private static func concatenateSegments(_ segmentURLs: [URL], outputDir: URL) async throws -> URL {
        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw VideoError.exportFailed("Failed to create video track")
        }

        var currentTime = CMTime.zero

        for segmentURL in segmentURLs {
            let asset = AVURLAsset(url: segmentURL)
            let duration = try await asset.load(.duration)
            let tracks = try await asset.loadTracks(withMediaType: .video)
            guard let sourceTrack = tracks.first else { continue }

            let timeRange = CMTimeRange(start: .zero, duration: duration)
            try videoTrack.insertTimeRange(timeRange, of: sourceTrack, at: currentTime)
            currentTime = CMTimeAdd(currentTime, duration)
        }

        // Export concatenated video
        let outputURL = outputDir.appendingPathComponent("joined_video.mp4")
        guard let exportSession = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            throw VideoError.exportFailed("Failed to create export session")
        }

        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4

        await exportSession.export()
        guard exportSession.status == .completed else {
            throw VideoError.exportFailed(exportSession.error?.localizedDescription ?? "Unknown")
        }

        Log.info(.video, "Concatenated \(segmentURLs.count) segments → \(outputURL.lastPathComponent)")
        return outputURL
    }

    // MARK: - Step 4: TTS voiceover

    private static func generateVoiceover(script: String, client: GeminiClient, outputDir: URL) async throws -> URL {
        let wav = try await client.speech(
            script, voice: "Kore", style: "warm, clear documentary narrator")
        let url = outputDir.appendingPathComponent("voiceover.wav")
        try wav.write(to: url)
        return url
    }

    // MARK: - Step 5: Mux video + audio

    /// Combine the concatenated video with the TTS voiceover audio.
    private static func muxVideoAndAudio(videoURL: URL, audioURL: URL, outputDir: URL) async throws -> URL {
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)

        let composition = AVMutableComposition()

        // Add video track
        let videoTracks = try await videoAsset.loadTracks(withMediaType: .video)
        if let sourceVideo = videoTracks.first,
           let compVideoTrack = composition.addMutableTrack(
               withMediaType: .video,
               preferredTrackID: kCMPersistentTrackID_Invalid
           ) {
            let videoDuration = try await videoAsset.load(.duration)
            try compVideoTrack.insertTimeRange(
                CMTimeRange(start: .zero, duration: videoDuration),
                of: sourceVideo,
                at: .zero
            )
        }

        // Add the full narration; if it runs past the video, time-scale it
        // to fit (pitch-preserved via the export's time-pitch algorithm)
        // instead of chopping it off mid-sentence.
        let audioTracks = try await audioAsset.loadTracks(withMediaType: .audio)
        if let sourceAudio = audioTracks.first,
           let compAudioTrack = composition.addMutableTrack(
               withMediaType: .audio,
               preferredTrackID: kCMPersistentTrackID_Invalid
           ) {
            let videoDuration = try await videoAsset.load(.duration)
            let audioDuration = try await audioAsset.load(.duration)
            try compAudioTrack.insertTimeRange(
                CMTimeRange(start: .zero, duration: audioDuration),
                of: sourceAudio,
                at: .zero
            )
            if audioDuration > videoDuration {
                compAudioTrack.scaleTimeRange(
                    CMTimeRange(start: .zero, duration: audioDuration),
                    toDuration: videoDuration
                )
                let speedup = audioDuration.seconds / videoDuration.seconds
                Log.info(.video, "Narration overran video by \(String(format: "%.1f", (speedup - 1) * 100))%; time-scaled to fit")
            }
        }

        // Export final muxed video
        let finalURL = outputDir.appendingPathComponent("lecture_video_final.mp4")
        guard let exportSession = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            throw VideoError.exportFailed("Failed to create mux export session")
        }

        exportSession.outputURL = finalURL
        exportSession.outputFileType = .mp4
        // Keeps the narrator's pitch natural when the audio was time-scaled.
        exportSession.audioTimePitchAlgorithm = .spectral

        await exportSession.export()
        guard exportSession.status == .completed else {
            throw VideoError.exportFailed(exportSession.error?.localizedDescription ?? "Unknown")
        }

        Log.info(.video, "Final video: \(finalURL.lastPathComponent)")
        return finalURL
    }
}
