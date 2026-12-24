import SwiftUI

/// The picture on a card, or a placeholder of the same size while it's being made, so
/// that the text doesn't move when it arrives.
struct CardIllustrationView: View {
    /// What Gemini is asked for.
    private static let aspectRatio: CGFloat = 3 / 2
    private static let maximumWidth: CGFloat = 480

    let image: UIImage?
    let isInProgress: Bool

    var body: some View {
        if let image {
            VStack(alignment: .trailing, spacing: 6) {
                picture(image)
                caption
            }
            .frame(maxWidth: Self.maximumWidth)
            .frame(maxWidth: .infinity)
            .transition(.opacity)
        } else if isInProgress {
            VStack(alignment: .trailing, spacing: 6) {
                placeholder
                // Takes up the same space.
                caption.hidden()
            }
            .frame(maxWidth: Self.maximumWidth)
            .frame(maxWidth: .infinity)
        }
    }

    private func picture(_ image: UIImage) -> some View {
        // Fills the frame, so that there's no gap between the picture and its border.
        Color.clear
            .aspectRatio(Self.aspectRatio, contentMode: .fit)
            .overlay { Image(uiImage: image).resizable().scaledToFill() }
            .clipShape(.rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.borderSubtle, lineWidth: 0.5))
            .accessibilityLabel("Illustration")
    }

    private var placeholder: some View {
        Theme.page
            .aspectRatio(Self.aspectRatio, contentMode: .fit)
            .shimmer(Theme.accent.opacity(0.06))
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "photo")
                        .font(.system(size: 22))
                        .foregroundStyle(Theme.accent.opacity(0.5))
                    Text("Drawing an illustration…")
                        .font(.appBody(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .clipShape(.rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.borderSoft, lineWidth: 0.5))
    }

    private var caption: some View {
        Text("AI illustration")
            .font(.appBody(size: 13))
            .foregroundStyle(Theme.textTertiary)
    }
}
