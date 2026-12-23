import SwiftUI

/// Covers the lecture while its video is being made.
struct VideoProgressView: View {
    let status: LectureVideoModel.Status
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()

            VStack(spacing: 20) {
                switch status {
                case .making(let step): progress(step)
                case .failed(let message): failure(message)
                }

                Button(action: onDismiss) {
                    Text(isFailed ? "Close" : "Cancel")
                        .font(.appBody(size: 15, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 20)
                        .frame(height: 36)
                        .background(Theme.statePill, in: .capsule)
                }
            }
            .padding(32)
            .background(Theme.surface, in: .rect(cornerRadius: 20))
            .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
            .padding(.horizontal, 32)
        }
    }

    private var isFailed: Bool {
        if case .failed = status { true } else { false }
    }

    @ViewBuilder
    private func progress(_ step: VideoMaker.Step) -> some View {
        ProgressView().controlSize(.large).tint(Theme.accent)
        Text(title(of: step))
            .font(.appBody(size: 17, weight: .medium))
            .foregroundStyle(Theme.textPrimary)
        if case .filming(let progress) = step {
            ProgressView(value: progress)
                .tint(Theme.accent)
                .frame(width: 200)
            Text("This may take several minutes")
                .font(.appBody(size: 14))
                .foregroundStyle(Theme.textTertiary)
        }
    }

    private func title(of step: VideoMaker.Step) -> String {
        switch step {
        case .writing: "Writing the script…"
        case .filming: "Making the scenes…"
        case .assembling: "Putting it together…"
        }
    }

    @ViewBuilder
    private func failure(_ message: String) -> some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 40))
            .foregroundStyle(Theme.danger)
        Text("The video couldn't be made")
            .font(.appBody(size: 17, weight: .medium))
            .foregroundStyle(Theme.textPrimary)
        Text(message)
            .font(.appBody(size: 14))
            .foregroundStyle(Theme.textTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 280)
    }
}
