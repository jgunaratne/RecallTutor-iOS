import RecallTutorCore
import SwiftUI

/// The home screen or the lecture, with everything that can appear over them.
struct MainView: View {
    @Environment(LectureModel.self) private var lecture
    @Environment(AISettings.self) private var settings
    @State private var isSidebarOpen = false
    @State private var showsSettings = false

    var body: some View {
        @Bindable var lecture = lecture
        ZStack {
            Theme.page.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                if lecture.isOpen {
                    LectureView()
                        // A new lecture starts at its first card.
                        .id(lecture.lectureID)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    HomeView()
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.35), value: lecture.isOpen)

            sidebar
        }
        .fullScreenCover(isPresented: isPresented(lecture.quiz, onDismiss: lecture.endQuiz)) {
            if let quiz = lecture.quiz { QuizView(quiz: quiz) }
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .sheet(isPresented: $lecture.showsKeySetup, onDismiss: lecture.keySetupClosed) { APIKeySetupView() }
        .alert(
            "Something went wrong",
            // The buttons take care of the error. Doing it here too would undo a retry.
            isPresented: isPresented(lecture.errorMessage, onDismiss: {}),
            presenting: lecture.errorMessage
        ) { _ in
            Button("Retry") { lecture.write() }
            Button("OK", role: .cancel) { lecture.dismissError() }
        } message: { message in
            Text(message)
        }
        .onAppear {
            if settings.entry.isEmpty { lecture.showsKeySetup = true }
        }
        // App Review's key takes a moment to arrive after opening the app.
        .onChange(of: settings.hasKey) { _, hasKey in
            if hasKey { lecture.showsKeySetup = false }
        }
    }

    /// Whether there's something to show, for things that belong to the model.
    private func isPresented<Item>(_ item: Item?, onDismiss: @escaping () -> Void) -> Binding<Bool> {
        Binding { item != nil } set: { if !$0 { onDismiss() } }
    }

    // MARK: - Header

    private var header: some View {
        ZStack {
            HStack(spacing: 8) {
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.accent)
                Text("Recall Tutor")
                    .font(.serifDisplay(size: 20))
                    .foregroundStyle(Theme.textPrimary)
            }

            HStack {
                CircleButton("Menu", systemImage: "line.3.horizontal") { showSidebar(true) }
                Spacer()
                if lecture.isOpen {
                    CircleButton("Close lecture", systemImage: "xmark") { lecture.close() }
                } else {
                    CircleButton("Settings", systemImage: "gearshape") { showsSettings = true }
                }
            }
        }
        .barTextSize()
        .padding(.horizontal, 16)
        .frame(height: 56)
    }

    // MARK: - Sidebar

    private func showSidebar(_ isOpen: Bool) {
        withAnimation(.easeOut(duration: 0.2)) { isSidebarOpen = isOpen }
    }

    /// Only there while it's open, because working out how well every topic is known
    /// takes a while with a long history.
    @ViewBuilder
    private var sidebar: some View {
        if isSidebarOpen {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture { showSidebar(false) }
                .transition(.opacity)

            SidebarView(
                onClose: { showSidebar(false) },
                onOpenSettings: {
                    showSidebar(false)
                    showsSettings = true
                }
            )
            .frame(width: 288)
            .padding(.leading, 8)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ignoresSafeArea(.keyboard)
            .transition(.move(edge: .leading))
        }
    }
}
