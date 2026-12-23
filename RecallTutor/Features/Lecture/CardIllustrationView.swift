import SwiftUI

/// The picture on a card, or a placeholder of the same size while it's being made, so
/// that the text doesn't move when it arrives.
struct CardIllustrationView: View {
    private static let height: CGFloat = 240

    let image: UIImage?
    let isInProgress: Bool

    var body: some View {
        if let image {
            VStack(alignment: .trailing, spacing: 6) {
                picture(image)
                caption
            }
            .transition(.opacity.combined(with: .scale(scale: 0.97)))
        } else if isInProgress {
            VStack(alignment: .trailing, spacing: 6) {
                placeholder
                // Takes up the same space.
                caption.hidden()
            }
        }
    }

    private func picture(_ image: UIImage) -> some View {
        // Fills the frame, so that there's no gap between the picture and its border.
        Color.clear
            .frame(height: Self.height)
            .overlay { Image(uiImage: image).resizable().scaledToFill() }
            .clipShape(.rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.borderSubtle, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.06), radius: 8, y: 4)
            .accessibilityLabel("Illustration")
    }

    private var placeholder: some View {
        Theme.page
            .frame(height: Self.height)
            .shimmer(Theme.accent.opacity(0.06))
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "photo")
                        .font(.system(size: 20))
                        .foregroundStyle(Theme.accent.opacity(0.5))
                    Text("Generating illustration…")
                        .font(.appBody(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .clipShape(.rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.borderSoft, lineWidth: 0.5))
    }

    private var caption: some View {
        Text("AI illustration")
            .font(.appBody(size: 11))
            .foregroundStyle(Theme.textTertiary.opacity(0.6))
    }
}
