import SwiftUI

/// The main thing to do on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        WideButtonLabel(label: configuration.label)
            .foregroundStyle(.white)
            .background(Theme.accent, in: .capsule)
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.8 : 1)
    }
}

/// The alternative to a primary button.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        WideButtonLabel(label: configuration.label)
            .foregroundStyle(Theme.textPrimary)
            .background(Theme.statePill, in: .capsule)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

private struct WideButtonLabel<Label: View>: View {
    let label: Label

    var body: some View {
        label
            .font(.appBody(size: 17, weight: .semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(.capsule)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}
