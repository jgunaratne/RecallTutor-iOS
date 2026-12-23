import RecallTutorCore
import SwiftUI

/// Empty-state home screen: greeting, topic chips, and the input card.
struct HomeView: View {
    @Environment(LectureModel.self) private var lecture
    @Environment(TopicsModel.self) private var topics
    @State private var input = ""
    @FocusState private var isInputFocused: Bool

    var body: some View {
        let status = lecture.history.topicStatus
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 16) {
                    Spacer(minLength: 12)

                    VStack(spacing: 24) {
                        Text("Select a topic to learn more about it. You'll get a mini lecture and a follow-up quiz.")
                            .font(.appBody(size: 17))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        ForEach(TopicCategory.allCases, id: \.self) { category in
                            sectionDivider(category.rawValue, icon: category.icon)
                            if topics.isLoading {
                                placeholders
                            } else {
                                topicGrid(category, status: status)
                            }
                        }
                    }
                    .animation(.easeOut(duration: 0.35), value: topics.isLoading)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .refreshable {
                await topics.refresh()
            }
            .scrollDismissesKeyboard(.interactively)
            // Tap anywhere outside the input card to unfocus and close the
            // keyboard (buttons/chips still take precedence over this tap).
            .onTapGesture {
                isInputFocused = false
            }

            // Input pinned to the bottom of the home screen. Errors present
            // as an alert from MainView, so nothing shifts the layout here.
            InputBar(input: $input, isFocused: $isInputFocused) {
                lecture.start(input)
                if lecture.isOpen { input = "" }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .task(id: topics.source) { await topics.load() }
    }

    private func sectionDivider(_ label: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Rectangle().fill(Theme.borderSoft).frame(height: 1)
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                Text(label)
                    .font(.appBody(size: 13, weight: .medium))
            }
            .foregroundStyle(Theme.textTertiary)
            .fixedSize()
            Rectangle().fill(Theme.borderSoft).frame(height: 1)
        }
    }

    // MARK: - Topics

    /// About as wide as real topics.
    private static let placeholderWidths: [CGFloat] = [90, 120, 75, 140, 100]

    private var placeholders: some View {
        FlowLayout(spacing: 8) {
            ForEach(Self.placeholderWidths.indices, id: \.self) { index in
                TopicChipPlaceholder(width: Self.placeholderWidths[index], position: index)
            }
        }
    }

    private func topicGrid(_ category: TopicCategory, status: [String: TopicStatus]) -> some View {
        GlassEffectContainer(spacing: 8) {
            FlowLayout(spacing: 8) {
                ForEach(topics.topics[category] ?? [], id: \.prompt) { topic in
                    TopicChip(topic: topic, status: status[topic.prompt]) {
                        lecture.open(topic: topic.prompt)
                    }
                }
                moreButton(category)
            }
        }
    }

    private func moreButton(_ category: TopicCategory) -> some View {
        let isLoading = topics.loadingMore.contains(category)
        return Button {
            Task { await topics.loadMore(in: category) }
        } label: {
            HStack(spacing: 4) {
                if isLoading {
                    // Small enough not to change the height of the button.
                    ProgressView()
                        .controlSize(.small)
                        .tint(Theme.textTertiary)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13))
                    Text("More")
                        .font(.appBody(size: 17))
                }
            }
            .frame(minHeight: 22)
            .foregroundStyle(Theme.textTertiary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.regular.interactive())
        }
        .disabled(isLoading)
    }
}
