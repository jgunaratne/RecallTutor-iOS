import SwiftUI

/// What the app does, the first time it's opened.
struct OnboardingView: View {
    private struct Page {
        let icon: String
        let title: String
        let text: String
    }

    private static let pages = [
        Page(
            icon: "graduationcap.fill", title: "Learn Anything",
            text: "Pick a topic and get a short illustrated lecture, written for your reading level."),
        Page(
            icon: "checklist", title: "Test Your Recall",
            text: "Take a quiz after each lecture. The questions check what you understood, not what you memorized."),
        Page(
            icon: "speaker.wave.2.fill", title: "Talk to Your Tutor",
            text: "Listen to the lecture, and ask a question out loud whenever you have one."),
    ]

    let onFinish: () -> Void

    @State private var currentPage = 0

    private var isLastPage: Bool { currentPage == Self.pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $currentPage) {
                ForEach(Self.pages.indices, id: \.self) { index in
                    // Scrolls when the text is too large to fit.
                    ViewThatFits(in: .vertical) {
                        page(Self.pages[index])
                        ScrollView { page(Self.pages[index]) }
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            controls
        }
        .background(Theme.page.ignoresSafeArea())
    }

    private func page(_ page: Page) -> some View {
        VStack(spacing: 20) {
            Image(systemName: page.icon)
                .font(.system(size: 52))
                .foregroundStyle(Theme.accent)
                .frame(width: 128, height: 128)
                .background(Theme.accent.opacity(0.1), in: .circle)
                .padding(.bottom, 12)
                .accessibilityHidden(true)
            Text(page.title)
                .font(.serifDisplay(size: 28, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(page.text)
                .font(.appBody(size: 19))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(4)
                // Three lines, so that the pages line up.
                .frame(minHeight: 84, alignment: .top)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .readableWidth(480)
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(Self.pages.indices, id: \.self) { index in
                    Circle()
                        .fill(index == currentPage ? Theme.accent : Theme.textTertiary.opacity(0.35))
                        .frame(width: 8, height: 8)
                }
            }
            .padding(.bottom, 12)
            .accessibilityElement()
            .accessibilityLabel("Page \(currentPage + 1) of \(Self.pages.count)")

            Button(isLastPage ? "Get Started" : "Next") {
                if isLastPage {
                    finish()
                } else {
                    withAnimation { currentPage += 1 }
                }
            }
            .buttonStyle(.primary)

            // Keeps its place, so that nothing moves on the last page.
            Button("Skip", action: finish)
                .font(.appBody(size: 17))
                .foregroundStyle(Theme.textTertiary)
                .frame(minHeight: 44)
                .opacity(isLastPage ? 0 : 1)
                .disabled(isLastPage)
                .accessibilityHidden(isLastPage)
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 16)
        .readableWidth(480)
    }

    private func finish() {
        withAnimation(.easeInOut(duration: 0.3), onFinish)
    }
}
