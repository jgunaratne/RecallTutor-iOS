import RecallTutorCore
import SwiftUI

/// The steps of a process, from top to bottom.
struct FlowBlockView: View {
    private static let badgeSize: CGFloat = 22

    let flow: FlowSpec

    var body: some View {
        DiagramCard(title: flow.title) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(flow.steps.indices, id: \.self) { index in
                    if index > 0 { arrow }
                    step(index)
                }
            }
        }
    }

    private var arrow: some View {
        Image(systemName: "arrow.down")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.accentGradient)
            .frame(width: Self.badgeSize)
            .padding(.vertical, 4)
            .accessibilityHidden(true)
    }

    private func step(_ index: Int) -> some View {
        HStack(spacing: 10) {
            // Not in the serif font, whose digits sit off center.
            Text("\(index + 1)")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(width: Self.badgeSize, height: Self.badgeSize)
                .background(Theme.accentGradient, in: .circle)
            Text(flow.steps[index])
                .font(.appBody(size: 17, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Theme.surface, in: .rect(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.borderSubtle, lineWidth: 0.5))
        }
    }
}
