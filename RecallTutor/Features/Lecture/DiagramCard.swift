import SwiftUI

/// The frame and title that charts and flow diagrams share.
struct DiagramCard<Content: View>: View {
    let title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.appBody(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.page.opacity(0.6), in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.borderSoft))
    }
}
