import RecallTutorCore
import SwiftUI

/// The cards of a lecture, one at a time, with controls below them.
struct CardPager: View {
    @Environment(LectureModel.self) private var lecture
    @Environment(AISettings.self) private var settings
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
            if let status = video.status {
                VideoStatusBar(status: status, onPlay: playVideo, onDismiss: video.dismiss)
            }
            if let tutor = lecture.voiceTutor { VoiceNotice(tutor: tutor) }
            controls
        }
        .onAppear { lecture.turnedToCard(currentIndex) }
        .onChange(of: currentIndex) { lecture.turnedToCard(currentIndex) }
        .onChange(of: lecture.finishedCards.count) { lecture.turnedToCard(currentIndex) }
        .onChange(of: lecture.isWriting, initial: true) {
            if !lecture.isWriting { illustrator.illustrate(cards, client: settings.client) }
        }
        .animation(.easeOut(duration: 0.25), value: video.status == nil)
        .sheet(isPresented: $showsVideoOptions, onDismiss: {
            // It was made before.
            if video.isReady { playVideo() }
        }) {
            VideoOptionsView(cards: cards, onMake: makeVideo)
        }
        .fullScreenCover(isPresented: Binding { video.video != nil } set: { if !$0 { video.video = nil } }) {
            if let url = video.video { VideoPlayerView(url: url) }
        }
        // Not when it's only behind the quiz: the student has paid for part of the video.
        .onDisappear { if lecture.quiz == nil { video.dismiss() } }
    }

    private func turn(to index: Int) {
        withAnimation(.easeOut(duration: 0.25)) {
            currentIndex = min(max(index, 0), cards.count - 1)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 0) {
            Text(lecture.title)
                .font(.appBody(size: 15, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if lecture.isWriting {
                writingIndicator
            } else {
                if settings.hasKey { videoButton }
                rewriteButton
            }
        }
        .barTextSize()
        .padding(.leading, 20)
        // Lines the icon up with the text, not the area around it.
        .padding(.trailing, 8)
        .padding(.vertical, 4)
        .readableWidth()
    }

    private var writingIndicator: some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small).tint(Theme.accent)
            Text("Writing…")
                .font(.appBody(size: 15))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, 12)
    }

    private var videoButton: some View {
        Button {
            showsVideoOptions = true
        } label: {
            headerIcon("film")
        }
        .buttonStyle(.plain)
        .disabled(video.isMaking || video.isReady)
        .opacity(video.isMaking || video.isReady ? 0.4 : 1)
        .accessibilityLabel("Make a video")
    }

    private func headerIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
    }

    /// Topics open as they were left, so this is the way to a new lecture on one.
    private var rewriteButton: some View {
        Button {
            confirmsRewrite = true
        } label: {
            headerIcon("arrow.clockwise")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Write a new lecture")
        .confirmationDialog(
            "Write a new lecture on this topic?", isPresented: $confirmsRewrite, titleVisibility: .visible
        ) {
            Button("Write New Lecture") {
                if let topic = lecture.topicPrompt { lecture.start(topic) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This one stays in your history.")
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
                    .padding(.bottom, 32)
                    .readableWidth()
                    .animation(.easeOut(duration: 0.3), value: illustrator.images[index] != nil)
                }
                .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Text fades out at the bottom instead of being cut off.
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [Theme.surface.opacity(0), Theme.surface], startPoint: .top, endPoint: .bottom)
                .frame(height: 28)
                .allowsHitTesting(false)
        }
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(cards.indices, id: \.self) { index in
                Capsule()
                    .fill(index == currentIndex ? Theme.accent : Theme.textTertiary.opacity(0.35))
                    .frame(width: index == currentIndex ? 18 : 6, height: 6)
                    .onTapGesture { turn(to: index) }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement()
        .accessibilityLabel("Card \(currentIndex + 1) of \(cards.count)")
    }

    // MARK: - Controls

    private var controls: some View {
        NavigationCapsule {
            ChevronButton(.back, isEnabled: currentIndex > 0) { turn(to: currentIndex - 1) }
            Spacer()
            if let tutor = lecture.voiceTutor { VoiceControlBar(tutor: tutor) }
            Spacer()
            if isLastCard, lecture.canTakeQuiz {
                ProminentNextButton(title: "Quiz") { lecture.startQuiz() }
            } else {
                ChevronButton(.next, isEnabled: !isLastCard) { turn(to: currentIndex + 1) }
            }
        }
    }

    private func playVideo() {
        // It would talk over the video.
        lecture.voiceTutor?.disconnect()
        video.play()
    }

    private func makeVideo(length: VideoLength, isFast: Bool) {
        guard let client = settings.client else { return }
        video.make(VideoMaker.Request(
            cards: cards, length: length, isFast: isFast,
            firstFrame: illustrator.images[currentIndex]?.jpegData(compressionQuality: 0.85)), client: client)
    }
}
