import Foundation
import Observation
import RecallTutorCore

/// Making and showing the video of a lecture.
@MainActor @Observable
final class LectureVideoModel {
    enum Status: Equatable {
        case making(VideoMaker.Step)
        case ready(URL)
        case failed(String)
    }

    /// `nil` when there's nothing going on.
    private(set) var status: Status?
    /// The video that's on screen.
    var video: URL?

    var isMaking: Bool { if case .making = status { true } else { false } }
    var isReady: Bool { if case .ready = status { true } else { false } }

    @ObservationIgnored private var task: Task<Void, Never>?

    func make(_ request: VideoMaker.Request, client: GeminiClient) {
        task?.cancel()
        guard !VideoCache.hasVideo(for: request) else {
            status = .ready(VideoCache.url(for: request))
            return
        }
        status = .making(.writing)
        task = Task {
            do {
                let maker = VideoMaker(client: client)
                let url = try await maker.make(request) { step in
                    // Not after being cancelled.
                    if self.isMaking { self.status = .making(step) }
                }
                guard !Task.isCancelled else { return }
                status = .ready(url)
            } catch {
                guard !Task.isCancelled else { return }
                Log.error(.video, "No video: \(error)")
                status = .failed(error.localizedDescription)
            }
        }
    }

    /// Show the finished video.
    func play() {
        guard case .ready(let url) = status else { return }
        video = url
        status = nil
    }

    /// Stop, or put away the result.
    func dismiss() {
        task?.cancel()
        status = nil
    }
}
