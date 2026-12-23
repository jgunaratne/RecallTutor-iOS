import SwiftUI

/// The Gemini key, the reading level and the privacy policy.
struct SettingsView: View {
    @Environment(ChatModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let settings = AISettings.shared
    @State private var showKeySetup = false
    @State private var keyCheck = KeyCheck.idle

    private enum KeyCheck: Equatable {
        case idle, checking, works
        case failed(String)
    }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                keySection

                Section {
                    Picker("Reading level", selection: $model.readingLevel) {
                        ForEach(ReadingLevel.allCases) { level in
                            Text(level.label).tag(level)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Reading level")
                } footer: {
                    Text("Sets the depth of lectures and the difficulty of quiz questions.")
                }

                Section {
                    Link("Privacy Policy", destination: AppLinks.privacy)
                }

                #if DEBUG
                Section("Development") {
                    Button("Replay Onboarding on Next Launch") {
                        UserDefaults.standard.set(false, forKey: "recalltutor_has_completed_onboarding")
                    }
                }
                #endif
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showKeySetup) { APIKeySetupView() }
            .onChange(of: settings.geminiKey) { keyCheck = .idle }
        }
    }

    // MARK: - The key

    private var keySection: some View {
        Section {
            if settings.hasKey {
                keyRow
                checkRow
                if case .failed(let message) = keyCheck {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Theme.danger)
                }
                Link("Manage Your Key at Google", destination: AppLinks.geminiKey)
            } else {
                Button("Add a Gemini Key") { showKeySetup = true }
            }
        } header: {
            Text("Gemini")
        } footer: {
            Text(settings.hasKey
                 ? "Lectures, quizzes, the voice tutor, illustrations and videos use this key. It's stored securely on this device and sent only to Google, which may charge you for heavy use. Illustrations and videos need billing turned on at Google."
                 : "Lectures, quizzes and the voice tutor need a Gemini key from Google, which takes about a minute to get.")
        }
    }

    private var keyRow: some View {
        HStack(spacing: 8) {
            LabeledContent("API Key", value: "Ends in \(settings.geminiKey.suffix(4))")
            Button("Remove Key", systemImage: "xmark.circle.fill") { settings.remove() }
                .labelStyle(.iconOnly)
                // Keeps the rest of the row from being part of the button.
                .buttonStyle(.plain)
                .foregroundStyle(Theme.textTertiary)
        }
    }

    private var checkRow: some View {
        Button {
            Task { await checkKey() }
        } label: {
            HStack {
                Text("Check Key")
                Spacer()
                switch keyCheck {
                case .checking:
                    ProgressView()
                case .works:
                    Label("Works", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Theme.correctBorder)
                case .idle, .failed:
                    EmptyView()
                }
            }
        }
        .disabled(keyCheck == .checking)
    }

    private func checkKey() async {
        let key = settings.geminiKey
        keyCheck = .checking
        let result: KeyCheck
        do {
            try await settings.check()
            result = .works
        } catch {
            result = .failed(error.localizedDescription)
        }
        // Not if it was changed or removed while waiting.
        if settings.geminiKey == key { keyCheck = result }
    }
}
