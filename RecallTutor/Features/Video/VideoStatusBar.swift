import SwiftUI

/// How far the video is, below the lecture, so the student can go on reading.
struct VideoStatusBar: View {
    let status: LectureVideoModel.Status
    let onPlay: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.appBody(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                switch status {
                case .making(.filming(let progress)):
                    ProgressView(value: progress).tint(Theme.accent)
                case .failed(let message):
                    Text(message)
                        .font(.appBody(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                case .making, .ready:
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if case .ready = status {
                Button("Play", action: onPlay)
                    .font(.appBody(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(minWidth: 44, minHeight: 44)
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel(isMaking ? "Stop making the video" : "Close")
        }
        .buttonStyle(.plain)
        .barTextSize()
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(Theme.page, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.borderSoft))
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .readableWidth()
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var isMaking: Bool {
        if case .making = status { true } else { false }
    }

    @ViewBuilder
    private var icon: some View {
        switch status {
        case .making:
            ProgressView().tint(Theme.accent)
        case .ready:
            Image(systemName: "film").foregroundStyle(Theme.accent)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger)
        }
    }

    private var title: String {
        switch status {
        case .making(.writing): "Writing the video's script…"
        case .making(.filming): "Making the scenes…"
        case .making(.assembling): "Putting the video together…"
        case .ready: "Your video is ready"
        case .failed: "The video couldn't be made"
        }
    }
}
