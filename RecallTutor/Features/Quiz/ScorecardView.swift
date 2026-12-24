import RecallTutorCore
import SwiftUI

/// Final score card with the progress ring and topic-mastery panel.
struct ScorecardView: View {
    let score: Int
    let total: Int
    let streak: Int
    let mastery: MasteryChange?
    let onReturnToHome: () -> Void
    let onGoDeeper: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var ringProgress: Double = 0

    private var ratio: Double { Double(score) / Double(total) }
    private var isPerfect: Bool { score == total }
    private var isZero: Bool { score == 0 }

    private var headline: String {
        if isPerfect { return "Perfect score" }
        if isZero { return "Worth another look" }
        return ratio >= 0.6 ? "Good work" : "Getting there"
    }

    private var subline: String {
        if isPerfect { return "You understood everything in this lecture." }
        if isZero { return "Read the lecture again, then take another quiz." }
        return ratio >= 0.6
            ? "You got most of the questions right."
            : "Reading the lecture again will help with the ones you missed."
    }

    private var ringColor: Color {
        isPerfect ? Theme.correctBorder : isZero ? Theme.danger : Theme.accent
    }

    var body: some View {
        VStack(spacing: 22) {
            // Score ring
            ZStack {
                Circle()
                    .stroke(Theme.borderSoft, lineWidth: 9)
                Circle()
                    .trim(from: 0, to: ringProgress)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text("\(score)/\(total)")
                        .font(.appBody(size: 28, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(Int((ratio * 100).rounded()))%")
                        .font(.appBody(size: 13))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .frame(width: 128, height: 128)
            .accessibilityElement(children: .combine)
            .onAppear {
                withAnimation(reducesMotion ? nil : .easeOut(duration: 1)) { ringProgress = ratio }
            }

            VStack(spacing: 8) {
                Text(headline)
                    .font(.serifDisplay(size: 22))
                    .foregroundStyle(Theme.textPrimary)
                Text(subline)
                    .font(.appBody(size: 17))
                    .lineSpacing(5)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.textSecondary)
            }

            if streak > 0 {
                Text("\(streak) in a row")
                    .font(.appBody(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.amberText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Theme.amberFill)
                    .clipShape(Capsule())
            }

            if let mastery {
                masteryPanel(mastery)
            }

            VStack(spacing: 8) {
                Button("Go Deeper on This Topic", action: onGoDeeper)
                    .buttonStyle(.primary)
                Button("Return to Home", action: onReturnToHome)
                    .buttonStyle(.secondary)
            }
        }
        .padding(24)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(0.035), radius: 14, y: 4)
        .frame(maxWidth: 400)
    }

    private var masteryTitle: some View {
        Text("Topic mastery")
            .font(.appBody(size: 15, weight: .semibold))
            .foregroundStyle(Theme.textPrimary)
    }

    /// Celebrates getting better: "Learning → Developing"
    private func masteryLevel(_ change: MasteryChange) -> some View {
        let level = change.after.level
        return Text(change.before < level ? "\(change.before.label) → \(level.label)" : level.label)
            .font(.appBody(size: 15, weight: .semibold))
            .foregroundStyle(level.textColor)
    }

    private func masteryPanel(_ change: MasteryChange) -> some View {
        let mastery = change.after
        return VStack(alignment: .leading, spacing: 8) {
            // One above the other when the text is too large for one line.
            ViewThatFits(in: .horizontal) {
                HStack {
                    masteryTitle
                    Spacer()
                    masteryLevel(change)
                }
                .lineLimit(1)
                VStack(alignment: .leading, spacing: 2) {
                    masteryTitle
                    masteryLevel(change)
                }
            }

            ProgressCapsule(progress: mastery.score, fill: mastery.level.fillColor, track: Theme.borderSubtle)
                .frame(height: 6)

            Text(mastery.feedback)
                .font(.appBody(size: 15))
                .lineSpacing(4)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(Theme.page.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Theme.borderSoft)
        )
    }
}
