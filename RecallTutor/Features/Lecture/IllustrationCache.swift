import CryptoKit
import RecallTutorCore
import UIKit

/// Card illustrations on disk, so that opening a lecture again doesn't mean paying for
/// them again.
///
/// Files are named after the card's text, because writing a lecture again changes the
/// order of its cards. They're in Application Support, where the system doesn't delete
/// them when it needs space.
///
/// Reading and decoding a picture takes long enough to be noticed, so none of it is done
/// on the main thread.
enum IllustrationCache {
    /// JPEG is far smaller than PNG and looks the same for soft illustrations.
    private static let quality: CGFloat = 0.85

    @concurrent
    static func image(for card: String) async -> UIImage? {
        guard let data = try? Data(contentsOf: url(for: card)) else { return nil }
        return await UIImage(data: data)?.byPreparingForDisplay()
    }

    /// - Returns: The picture, ready to show. `nil` if the data isn't one.
    @concurrent
    static func save(_ data: Data, for card: String) async -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        do {
            try createFolder()
            try image.jpegData(compressionQuality: quality)?.write(to: url(for: card), options: .atomic)
        } catch {
            Log.error(.storage, "Couldn't save an illustration: \(error.localizedDescription)")
        }
        return await image.byPreparingForDisplay()
    }

    private static let folder = URL.applicationSupportDirectory.appending(path: "CardImages", directoryHint: .isDirectory)

    private static func url(for card: String) -> URL {
        folder.appending(path: "\(SHA256.hash(data: Data(card.utf8)).hexString).jpg")
    }

    private static func createFolder() throws {
        guard !FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // They can be made again, so they don't belong in a backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var folder = folder
        try folder.setResourceValues(values)
    }
}

extension Sequence<UInt8> {
    /// Two lowercase digits for each byte.
    var hexString: String { map { String(format: "%02x", $0) }.joined() }
}
