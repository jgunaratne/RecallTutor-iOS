import CryptoKit
import Foundation

/// Finished videos. In Caches, where the system can remove them when it needs space.
enum VideoCache {
    /// Depends on everything that makes a difference to how the video looks.
    static func url(for request: VideoMaker.Request) -> URL {
        let folder = URL.cachesDirectory.appending(path: "LectureVideos", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let digest = SHA256.hash(data: Data(request.cards.joined(separator: "\n").utf8))
        let name = "lecture_\(digest.prefix(8).hexString)_\(request.length.seconds)s\(request.isFast ? "_fast" : "")"
        return folder.appending(path: "\(name).mp4")
    }

    static func hasVideo(for request: VideoMaker.Request) -> Bool {
        FileManager.default.fileExists(atPath: url(for: request).path)
    }
}
