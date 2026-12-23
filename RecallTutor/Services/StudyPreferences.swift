import Foundation
import Observation
import RecallTutorCore

/// Choices the student made, kept between launches.
@MainActor @Observable
final class StudyPreferences {
    private static let readingLevelKey = "recalltutor_reading_level"
    private static let onboardingKey = "recalltutor_has_completed_onboarding"

    var readingLevel: ReadingLevel {
        didSet { defaults.set(readingLevel.rawValue, forKey: Self.readingLevelKey) }
    }

    var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Self.onboardingKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        readingLevel = defaults.string(forKey: Self.readingLevelKey).flatMap(ReadingLevel.init) ?? .high
        hasCompletedOnboarding = defaults.bool(forKey: Self.onboardingKey)
    }
}
