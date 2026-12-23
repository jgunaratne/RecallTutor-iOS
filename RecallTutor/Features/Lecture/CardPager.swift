import RecallTutorCore
import SwiftUI

/// The cards of a lecture, one at a time, with controls below them.
struct CardPager: View {
    @Environment(LectureModel.self) private var lecture
    @State private var currentIndex = 0
    @State private var illustrator = CardIllustrator()
    @State private var video = LectureVideoModel()
    @State private var showsVideoOptions = false
    @State private var confirmsRewrite = false

    private var cards: [String] { lecture.cards }
    private var isLastCard: Bool { currentIndex >= cards.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            header
            pages
            if cards.count > 1 { dots }
            controls
        }
        .onAppear { lecture.turnedToCard(currentIndex) }
        .onChange(of: currentIndex) { lecture.turnedToCard(currentIndex) }
        .onChange(of: lecture.finishedCards.count) { lecture.turnedToCard(currentIndex) }
        .onChange(of: lecture.isWriting, initial: true) {
            if !lecture.isWriting { illustrator.illustrate(cards) }
        }
        .overlay {
            if let status = video.status {
                VideoProgressView(status: status, onDismiss: video.dismiss)
            }
        }
        .fullScreenCover(isPresented: $showsVideoOptions) {
            VideoOptionsDialog(cards: cards, onGenerate: makeVideo)
        }
        .fullScreenCover(isPresented: Binding { video.video != nil } set: { if !$0 { video.video = nil } }) {
            if let url = video.video { VideoPlayerView(url: url) }
        }
        .onDisappear(perform: video.dismiss)
    }

    private func turn(to index: Int) {
        withAnimation(.easeOut(duration: 0.25)) {
            currentIndex = min(max(index, 0), cards.count - 1)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            Text("LECTURE NOTES")
                .font(.appBody(size: 13, weight: .medium))
                .tracking(0.5)
                .foregroundStyle(Theme.textTertiary)
            Spacer()
            if lecture.isWriting, !isLastCard { writingIndicator }
            if cards.count > 1 {
                Text("\(currentIndex + 1) of \(cards.count)")
                    .font(.appBody(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textTertiary)
            }
            if !lecture.isWriting { rewriteButton }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var writingIndicator: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(Theme.accentGradient)
                .frame(width: 6, height: 6)
            Text("Writing")
                .font(.appBody(size: 13))
                .foregroundStyle(Theme.accentGradient)
        }
    }

    /// Topics open as they were left, so this is the way to a new lecture on one.
    private var rewriteButton: some View {
        Button {
            confirmsRewrite = true
        } label: {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Regenerate lecture")
        .confirmationDialog(
            "Generate a new lecture on this topic?", isPresented: $confirmsRewrite, titleVisibility: .visible
        ) {
            Button("Regenerate", role: .destructive) {
                if let topic = lecture.topicPrompt { lecture.start(topic) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The current lecture stays in your history.")
        }
    }

    // MARK: - Cards

    private var pages: some View {
        TabView(selection: $currentIndex) {
            ForEach(cards.indices, id: \.self) { index in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        CardIllustrationView(
                            image: illustrator.images[index],
                            isInProgress: illustrator.inProgress.contains(index))
                        MarkdownText(content: cards[index])
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 20)
                    .animation(.easeOut(duration: 0.3), value: illustrator.images[index] != nil)
                }
                .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var dots: some View {
        HStack(spacing: 5) {
            ForEach(cards.indices, id: \.self) { index in
                Capsule()
                    .fill(index == currentIndex ? Theme.accent : Theme.borderSubtle)
                    .frame(width: index == currentIndex ? 14 : 5, height: 5)
                    .onTapGesture { turn(to: index) }
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 4)
        .accessibilityHidden(true)
    }

    // MARK: - Controls

    private var controls: some View {
        NavigationCapsule {
            ChevronButton(.back, isEnabled: currentIndex > 0) { turn(to: currentIndex - 1) }
            Spacer()
            if let tutor = lecture.voiceTutor { VoiceControlBar(tutor: tutor) }
            if AISettings.shared.hasKey, !lecture.isWriting { videoButton }
            Spacer()
            if isLastCard, lecture.canTakeQuiz {
                ProminentNextButton(title: "Quiz") { lecture.startQuiz() }
            } else {
                ChevronButton(.next, isEnabled: !isLastCard) { turn(to: currentIndex + 1) }
            }
        }
    }

    private var videoButton: some View {
        Button {
            showsVideoOptions = true
        } label: {
            Image(systemName: "film")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Create video")
    }

    private func makeVideo(length: VideoLength, isFast: Bool) {
        // It would talk over the video.
        lecture.voiceTutor?.disconnect()
        video.make(VideoMaker.Request(
            cards: cards, length: length, isFast: isFast,
            firstFrame: illustrator.images[currentIndex]?.jpegData(compressionQuality: 0.85)))
    }
}
