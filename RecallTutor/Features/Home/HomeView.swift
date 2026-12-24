import RecallTutorCore
import SwiftUI

/// Suggested topics, and a place to type one.
struct HomeView: View {
    @Environment(LectureModel.self) private var lecture
    @Environment(TopicsModel.self) private var topics
    @State private var input = ""
    @FocusState private var isInputFocused: Bool

    var body: some View {
        let status = lecture.history.topicStatus
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("Pick a topic, or type one of your own. You'll get a short lecture and then a quiz.")
                        .font(.appBody(size: 17))
                        .foregroundStyle(Theme.textSecondary)

                    ForEach(TopicCategory.allCases, id: \.self) { category in
                        VStack(alignment: .leading, spacing: 12) {
                            sectionTitle(category)
                            if let suggestions = topics.topics[category] {
                                topicGrid(category, suggestions, status: status)
                            } else {
                                placeholders
                            }
                        }
                    }
                }
                .animation(.easeOut(duration: 0.35), value: topics.topics)
                .padding(20)
                .readableWidth()
            }
            .refreshable {
                // SwiftUI cancels a refresh when the view changes, which replacing the topics does.
                await Task { await topics.showNew() }.value
            }
            .scrollDismissesKeyboard(.interactively)
            .onTapGesture {
                isInputFocused = false
            }

            InputBar(input: $input, isFocused: $isInputFocused) {
                lecture.start(input)
                if lecture.isOpen { input = "" }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .readableWidth()
        }
        .task(id: topics.source) {
            // Not cancelled when a lecture is opened, so the topics are there afterwards.
            await Task { await topics.load() }.value
        }
    }

    private func sectionTitle(_ category: TopicCategory) -> some View {
        HStack(spacing: 6) {
            Image(systemName: category.icon)
                .font(.subheadline)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text(category.rawValue)
                .font(.appBody(size: 17, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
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

    private func topicGrid(
        _ category: TopicCategory, _ suggestions: [Topic], status: [String: TopicStatus]
    ) -> some View {
        GlassEffectContainer(spacing: 8) {
            FlowLayout(spacing: 8) {
                ForEach(suggestions, id: \.prompt) { topic in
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
                        .font(.footnote)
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
        .accessibilityLabel("More topics in \(category.rawValue)")
    }
}
