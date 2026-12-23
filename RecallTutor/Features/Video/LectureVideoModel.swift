import Foundation
import Observation
import RecallTutorCore

/// Making and showing the video of a lecture.
@MainActor @Observable
final class LectureVideoModel {
    enum Status: Equatable {
        case making(VideoMaker.Step)
        case failed(String)
    }

    /// `nil` when there's nothing going on.
    private(set) var status: Status?
    /// The finished video, while it's being shown.
    var video: URL?

    @ObservationIgnored private var task: Task<Void, Never>?

    func make(_ request: VideoMaker.Request) {
        task?.cancel()
        status = .making(.writing)
        task = Task {
            do {
                let maker = VideoMaker(client: AISettings.shared.client)
                video = try await maker.make(request) { step in
                    // Not after being cancelled.
                    if self.status != nil { self.status = .making(step) }
                }
                status = nil
            } catch {
                guard !Task.isCancelled else { return }
                Log.error(.video, "No video: \(error)")
                status = .failed(error.localizedDescription)
            }
        }
    }

    /// Stop, or put away the error.
    func dismiss() {
        task?.cancel()
        status = nil
    }
}
