import RecallTutorCore
import SwiftUI

/// The lecture on screen: its cards, or what there is instead while there are none.
struct LectureView: View {
    @Environment(LectureModel.self) private var lecture

    var body: some View {
        Group {
            if !lecture.cards.isEmpty {
                CardPager()
            } else if lecture.isWriting {
                preparing
            } else if lecture.isUnfinished {
                unfinished
            } else {
                // It has just been closed, and is on its way out.
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface.ignoresSafeArea(edges: .bottom))
    }

    private var preparing: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
                .tint(Theme.accent)
            Text("Preparing lecture notes…")
                .font(.appBody(size: 17))
                .foregroundStyle(Theme.textTertiary)
        }
    }

    /// The app was closed, or the lecture was, while it was being written.
    private var unfinished: some View {
        VStack(spacing: 16) {
            Image(systemName: "text.page.slash")
                .font(.system(size: 32))
                .foregroundStyle(Theme.textTertiary)
            Text("This lecture didn't finish generating.")
                .font(.appBody(size: 16))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            Button("Generate it now") { lecture.write() }
                .font(.appBody(size: 16, weight: .medium))
                .foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, 32)
    }
}
