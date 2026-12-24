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
            topic
            Text("Writing your lecture…")
                .font(.appBody(size: 17))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, 32)
        .readableWidth(480)
    }

    /// The app was closed, or the lecture was, while it was being written.
    private var unfinished: some View {
        VStack(spacing: 16) {
            topic
            Text("This lecture was interrupted before it was finished.")
                .font(.appBody(size: 17))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            Button("Write It Again") { lecture.write() }
                .buttonStyle(.primary)
                .padding(.top, 8)
        }
        .padding(.horizontal, 32)
        .readableWidth(480)
    }

    private var topic: some View {
        Text(lecture.title)
            .font(.serifDisplay(size: 20))
            .foregroundStyle(Theme.textPrimary)
            .multilineTextAlignment(.center)
            .lineLimit(4)
    }
}
