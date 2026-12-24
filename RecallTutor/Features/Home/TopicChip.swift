import RecallTutorCore
import SwiftUI

/// A suggested topic, marked if it has been studied.
struct TopicChip: View {
    let topic: Topic
    let status: TopicStatus?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if status == .quizzed {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.correctBorder)
                } else if status == .started {
                    Image(systemName: "circle.lefthalf.filled")
                        .font(.footnote)
                        .foregroundStyle(Theme.amberBar)
                }
                Text(topic.label)
                    .font(.appBody(size: 17))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
        }
        .accessibilityValue(status == .quizzed ? "Quiz taken" : status == .started ? "Started" : "")
    }
}

/// Stands in for a topic that's still loading. A row of them doesn't move in step.
struct TopicChipPlaceholder: View {
    let width: CGFloat
    let position: Int

    var body: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(Theme.textTertiary.opacity(0.1))
            .shimmer(Theme.textTertiary.opacity(0.25), delay: Double(position) * 0.08)
            .clipShape(.rect(cornerRadius: 20))
            .frame(width: width, height: 42)
    }
}
