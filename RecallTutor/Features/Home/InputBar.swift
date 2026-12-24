import SwiftUI

/// Where the student types a topic of their own.
struct InputBar: View {
    @Binding var input: String
    var isFocused: FocusState<Bool>.Binding
    let onSend: () -> Void

    private var isEmpty: Bool { input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(
                "What would you like to learn?", text: $input,
                prompt: Text("What would you like to learn?").foregroundStyle(Theme.textTertiary), axis: .vertical
            )
            .font(.appBody(size: 17))
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1...5)
            .focused(isFocused)
            .submitLabel(.send)
            // Return adds a line to a text field that can grow, instead of submitting it.
            .onChange(of: input) { old, new in
                guard new.count == old.count + 1, new.contains("\n"), !old.contains("\n") else { return }
                input = old
                if !isEmpty { onSend() }
            }
            .padding(.vertical, 10)

            Button(action: onSend) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(isEmpty ? Theme.textTertiary : .white)
                    .frame(width: 36, height: 36)
                    .background(isEmpty ? Theme.statePill : Theme.accent, in: .circle)
                    .frame(width: 44, height: 44)
            }
            .disabled(isEmpty)
            .accessibilityLabel("Send")
        }
        .padding(.leading, 18)
        .padding(.trailing, 6)
        .padding(.vertical, 4)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }
}
