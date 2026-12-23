import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// Puts a video together from its scenes and narration.
public enum VideoEditor {
    public enum EditError: LocalizedError {
        case noScenes, cannotExport

        public var errorDescription: String? { "The video couldn't be put together. Try again." }
    }

    /// Join the scenes and replace their sound with the narration.
    ///
    /// Done in one go, because every export costs time and picture quality.
    public static func assemble(scenes: [URL], narration: URL, into output: URL) async throws {
        let composition = AVMutableComposition()
        guard let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let audio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw EditError.cannotExport }

        var length = CMTime.zero
        for scene in scenes {
            let asset = AVURLAsset(url: scene)
            guard let track = try await asset.loadTracks(withMediaType: .video).first else { continue }
            // The picture can be shorter than the sound, which would leave a gap.
            let range = try await track.load(.timeRange)
            try video.insertTimeRange(range, of: track, at: length)
            length = length + range.duration
        }
        guard length > .zero else { throw EditError.noScenes }

        let voice = AVURLAsset(url: narration)
        if let track = try await voice.loadTracks(withMediaType: .audio).first {
            let range = try await track.load(.timeRange)
            try audio.insertTimeRange(range, of: track, at: .zero)
            // Speak a little faster rather than be cut off.
            if range.duration > length {
                audio.scaleTimeRange(CMTimeRange(start: .zero, duration: range.duration), toDuration: length)
            }
        }

        guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw EditError.cannotExport
        }
        // Keeps the voice's pitch when it's sped up.
        export.audioTimePitchAlgorithm = .spectral
        try await export.export(to: output, as: .mp4)
    }

    /// The end of a scene as a JPEG, for the next one to start from.
    public static func lastFrame(of scene: URL) async throws -> Data {
        let asset = AVURLAsset(url: scene)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.2, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = .zero
        let end = try await asset.load(.duration) - CMTime(seconds: 0.05, preferredTimescale: 600)
        let image = try await generator.image(at: end).image

        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw EditError.cannotExport
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw EditError.cannotExport }
        return data as Data
    }
}
