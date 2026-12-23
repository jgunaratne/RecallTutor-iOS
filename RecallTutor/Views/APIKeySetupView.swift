import SwiftUI

enum AppLinks {
    static let geminiKey = URL(string: "https://aistudio.google.com/apikey")!
    static let privacy = URL(string: "https://gunaratne.com/recall-tutor/privacy")!
}

/// Getting a Gemini key from Google and adding it.
struct APIKeySetupView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var isChecking = false
    @State private var errorMessage: String?
    @State private var saveTask: Task<Void, Never>?
    @FocusState private var isKeyFocused: Bool

    private var trimmedKey: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    header
                    getKeyCard
                    addKeyCard
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.page)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not Now") { dismiss() }
                }
            }
        }
        .onDisappear { saveTask?.cancel() }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "graduationcap.fill")
                .font(.system(size: 44))
                .foregroundStyle(Theme.accentGradient)
                .accessibilityHidden(true)
            Text("Set up your tutor")
                .font(.serifDisplay(size: 26, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("Lectures, quizzes and the voice tutor run on Google's Gemini. You need a key from Google.")
                .font(.appBody(size: 17))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private var getKeyCard: some View {
        card {
            Text("1. Get a key")
                .font(.appBody(size: 19, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("Sign in with your Google account, tap Create API Key, then copy it. It takes about a minute. Lectures, quizzes and the voice tutor are free up to a limit. Illustrations and videos need billing turned on at Google.")
                .font(.appBody(size: 16))
                .foregroundStyle(Theme.textSecondary)
            Link(destination: AppLinks.geminiKey) {
                Label("Get a Key from Google", systemImage: "arrow.up.right.square")
                    .font(.appBody(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(Theme.accentStrong)
        }
    }

    private var addKeyCard: some View {
        card {
            Text("2. Paste it here")
                .font(.appBody(size: 19, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)

            HStack(spacing: 8) {
                // Readable, so it's easy to check.
                TextField("Gemini API key", text: $key)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($isKeyFocused)
                    .submitLabel(.done)
                    .onSubmit { save() }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(Theme.statePill, in: .rect(cornerRadius: 14))

                PasteButton(payloadType: String.self) { strings in
                    // Called off the main thread.
                    let pasted = strings.first ?? ""
                    Task { @MainActor in key = pasted }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.capsule)
                .tint(Theme.accentStrong)
            }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.appBody(size: 15))
                    .foregroundStyle(Theme.danger)
            }

            Text("Recall Tutor sends your topics, lectures and, when you ask the voice tutor something, your voice straight to Google. If your key is on Google's free tier, Google may use this to improve its products.")
                .font(.appBody(size: 15))
                .foregroundStyle(Theme.textSecondary)
            Link("Privacy Policy", destination: AppLinks.privacy)
                .font(.appBody(size: 15))
                .tint(Theme.accentStrong)

            Button(action: save) {
                Group {
                    if isChecking {
                        ProgressView()
                    } else {
                        Text("Agree and Turn On")
                    }
                }
                .font(.appBody(size: 17, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(Theme.accentStrong)
            .disabled(trimmedKey.isEmpty || isChecking)

            Text("Your key is stored securely on this device and sent only to Google.")
                .font(.appBody(size: 15))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func card(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(Theme.surface, in: .rect(cornerRadius: 20))
    }

    private func save() {
        guard !trimmedKey.isEmpty, !isChecking else { return }
        isKeyFocused = false
        isChecking = true
        errorMessage = nil
        saveTask = Task {
            defer { isChecking = false }
            do {
                try await AISettings.shared.use(trimmedKey)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
