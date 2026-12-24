import RecallTutorCore
import SwiftUI

/// Choosing how long the video of a lecture should be.
struct VideoOptionsView: View {
    let cards: [String]
    /// Called with the length, and whether to be fast.
    let onMake: (VideoLength, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    // Three times as quick, which is worth the visible cuts for most lectures.
    @AppStorage("recalltutor_video_fast_generation") private var isFast = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(VideoLength.allCases) { length in
                        Button {
                            onMake(length, isFast)
                            dismiss()
                        } label: {
                            row(length)
                        }
                    }
                } footer: {
                    Text("Making a video takes a few minutes, and you can keep reading while you wait. Google bills your account for it.")
                }

                Section {
                    Toggle("Make it faster", isOn: $isFast)
                        .tint(Theme.accent)
                } footer: {
                    Text("Scenes are made at the same time, so they may not match as well.")
                }
            }
            .navigationTitle("Make a Video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ length: VideoLength) -> some View {
        HStack {
            Text(length.label)
            Spacer()
            if VideoCache.hasVideo(for: VideoMaker.Request(cards: cards, length: length, isFast: isFast)) {
                Text("Ready to play").foregroundStyle(Theme.textTertiary)
            }
        }
        .contentShape(.rect)
    }
}
