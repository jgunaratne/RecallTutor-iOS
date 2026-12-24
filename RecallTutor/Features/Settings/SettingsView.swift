import RecallTutorCore
import SwiftUI

/// The Gemini key, the reading level and the privacy policy.
struct SettingsView: View {
    @Environment(StudyPreferences.self) private var preferences
    @Environment(\.dismiss) private var dismiss
    @Environment(AISettings.self) private var settings
    @State private var showKeySetup = false
    @State private var confirmsRemoval = false
    @State private var keyCheck = KeyCheck.idle

    private enum KeyCheck: Equatable {
        case idle, checking, works
        case failed(String)
    }

    var body: some View {
        @Bindable var preferences = preferences
        NavigationStack {
            Form {
                keySection

                Section {
                    Picker("Reading level", selection: $preferences.readingLevel) {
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
                    Button("Replay Onboarding") { preferences.hasCompletedOnboarding = false }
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
            .onChange(of: settings.entry) { keyCheck = .idle }
        }
    }

    // MARK: - The key

    private var keySection: some View {
        Section {
            if !settings.entry.isEmpty {
                keyRow
                checkRow
                if case .failed(let message) = keyCheck {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Theme.danger)
                }
                if !settings.usesReviewCode {
                    Link("Manage Your Key at Google", destination: AppLinks.geminiKey)
                }
                removeRow
            } else {
                Button("Add a Gemini Key") { showKeySetup = true }
            }
        } header: {
            Text("Gemini")
        } footer: {
            Text(keyFooter)
        }
    }

    private var keyFooter: String {
        if settings.entry.isEmpty {
            "Lectures, quizzes and the voice tutor need a Gemini key from Google, which takes about a minute to get."
        } else if settings.usesReviewCode {
            "Recall Tutor is using a Gemini key lent for App Review."
        } else {
            "Lectures, quizzes, the voice tutor, illustrations and videos use this key. It's stored securely on this device and sent only to Google, which may charge you for heavy use. Illustrations and videos need billing turned on at Google."
        }
    }

    private var keyRow: some View {
        LabeledContent(
            settings.usesReviewCode ? "App Review Code" : "API Key", value: "Ends in \(settings.entry.suffix(4))")
    }

    private var removeRow: some View {
        Button("Remove Key", role: .destructive) { confirmsRemoval = true }
            .confirmationDialog(
                "Remove your Gemini key?", isPresented: $confirmsRemoval, titleVisibility: .visible
            ) {
                Button("Remove Key", role: .destructive) { settings.remove() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You'll need a key to make new lectures and quizzes. The ones you have stay on this device.")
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
        let entry = settings.entry
        keyCheck = .checking
        let result: KeyCheck
        do {
            try await settings.check()
            result = .works
        } catch {
            result = .failed(error.localizedDescription)
        }
        // Not if it was changed or removed while waiting.
        if settings.entry == entry { keyCheck = result }
    }
}
