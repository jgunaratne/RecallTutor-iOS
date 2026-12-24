import RecallTutorCore
import SwiftUI

/// The lectures so far, and the way to a new one and the settings.
struct SidebarView: View {
    @Environment(LectureModel.self) private var lecture
    @Environment(StudyPreferences.self) private var preferences
    let onClose: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Recall Tutor")
                    .font(.serifDisplay(size: 17))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Close menu")
            }
            .padding(.horizontal, 16)
            .frame(height: 56)

            Button {
                lecture.close()
                onClose()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.body.weight(.medium))
                    Text("New Lecture")
                        .font(.appBody(size: 17, weight: .medium))
                }
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.statePill, in: .rect(cornerRadius: 12))
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

            if lecture.history.conversations.isEmpty {
                Text("Lectures you open are kept here.")
                    .font(.appBody(size: 17))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                Spacer()
            } else {
                Text("Recents")
                    .font(.appBody(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)

                List(lecture.history.conversations) { conversation in
                    ConversationRow(conversation: conversation, isActive: conversation.id == lecture.conversationID) {
                        lecture.open(conversation)
                        onClose()
                    }
                    .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .swipeActions(allowsFullSwipe: false) { deleteButton(conversation) }
                    .contextMenu { deleteButton(conversation) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }

            Divider()

            Button(action: onOpenSettings) {
                HStack(spacing: 10) {
                    Image(systemName: "gearshape").font(.body)
                    Text("Settings").font(.appBody(size: 17))
                    Spacer()
                    Text(preferences.readingLevel.label)
                        .font(.appBody(size: 15))
                        .foregroundStyle(Theme.textTertiary)
                }
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxHeight: .infinity)
        .background(Theme.page, in: .rect(cornerRadius: 24))
        .clipShape(.rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.15), radius: 20)
    }

    private func deleteButton(_ conversation: Conversation) -> some View {
        Button("Delete", systemImage: "trash", role: .destructive) { lecture.delete(conversation) }
    }
}

private struct ConversationRow: View {
    let conversation: Conversation
    let isActive: Bool
    let onSelect: () -> Void

    var body: some View {
        let mastery = Mastery.compute(for: conversation)
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 4) {
                Text(conversation.title)
                    .font(.appBody(size: 17))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    Text(mastery.level.label)
                        .font(.appBody(size: 13, weight: .semibold))
                        .foregroundStyle(mastery.level.textColor)
                    if let last = conversation.quizzes.last {
                        Text("· \(last.score)/\(last.total)")
                            .font(.appBody(size: 13))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(isActive ? Theme.statePill : .clear, in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
