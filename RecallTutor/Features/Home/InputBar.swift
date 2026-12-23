import SwiftUI

/// Where the student types a topic of their own.
struct InputBar: View {
    @Binding var input: String
    var isFocused: FocusState<Bool>.Binding
    let onSend: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("What would you like to learn?", text: $input, axis: .vertical)
                .font(.appBody(size: 17))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...5)
                .focused(isFocused)
                .onSubmit(onSend)

            HStack {
                Spacer()
                Button(action: onSend) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Theme.accentGradient, in: .circle)
                }
                .accessibilityLabel("Send")
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }
}
