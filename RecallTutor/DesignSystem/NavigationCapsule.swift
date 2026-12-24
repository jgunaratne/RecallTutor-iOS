import SwiftUI

/// The glass bar at the bottom of lectures and quizzes.
struct NavigationCapsule<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 4) { content }
            .barTextSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .readableWidth()
    }
}

/// Back or next in a `NavigationCapsule`.
struct ChevronButton: View {
    enum Direction {
        case back, next
    }

    let direction: Direction
    let isEnabled: Bool
    let action: () -> Void

    init(_ direction: Direction, isEnabled: Bool = true, action: @escaping () -> Void) {
        self.direction = direction
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: direction == .back ? "chevron.left" : "chevron.right")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(direction == .back ? "Back" : "Next")
    }
}

/// The main action in a `NavigationCapsule`.
struct ProminentNextButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title).font(.appBody(size: 17, weight: .semibold))
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
            }
            .fixedSize()
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Theme.accent, in: .capsule)
        }
        .buttonStyle(.plain)
    }
}
