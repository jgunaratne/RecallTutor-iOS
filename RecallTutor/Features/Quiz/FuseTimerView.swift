import SwiftUI

/// Shows how much time is left. The quiz itself keeps the time.
struct FuseTimerView: View {
    let startedAt: Date
    let duration: TimeInterval

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let left = 1 - context.date.timeIntervalSince(startedAt) / duration
            ProgressCapsule(
                progress: left, fill: left > 0.3 ? Theme.accent : Theme.danger, track: Theme.borderSoft)
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}
