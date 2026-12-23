import SwiftUI

/// A round glass button with an icon, for headers.
struct CircleButton: View {
    let label: LocalizedStringKey
    let systemImage: String
    let action: () -> Void

    init(_ label: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) {
        self.label = label
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: .circle)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(label)
    }
}
