import Foundation
import os

/// Logging that can be filtered by category in Console.
public enum Log {
    public enum Category: String {
        case ai, liveAudio, liveSession, storage, video
    }

    private static func logger(_ category: Category) -> Logger {
        Logger(subsystem: Bundle.main.bundleIdentifier ?? "RecallTutor", category: category.rawValue)
    }

    public static func info(_ category: Category, _ message: String) {
        logger(category).info("\(message, privacy: .public)")
    }

    public static func error(_ category: Category, _ message: String) {
        logger(category).error("\(message, privacy: .public)")
    }
}
