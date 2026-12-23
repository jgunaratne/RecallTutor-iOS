import RecallTutorCore
import SwiftUI

extension MasteryLevel {
    var textColor: Color {
        switch self {
        case .notStarted, .learning: Theme.textTertiary
        case .developing: Theme.amberText
        case .proficient, .mastered: Theme.correctText
        }
    }

    var fillColor: Color {
        switch self {
        case .notStarted: Theme.borderSubtle
        case .learning: Theme.accent.opacity(0.6)
        case .developing: Theme.amberBar
        case .proficient: Theme.emeraldBar
        case .mastered: Theme.correctBorder
        }
    }
}
