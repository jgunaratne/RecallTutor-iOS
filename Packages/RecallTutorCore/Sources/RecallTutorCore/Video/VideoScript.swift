import Foundation

/// What's said in a video and what's shown.
public struct VideoScript: Decodable, Sendable {
    private struct Scene: Decodable {
        let prompt: String
    }

    public let narration: String
    private let scenes: [Scene]

    public var scenePrompts: [String] { scenes.map(\.prompt) }

    private enum CodingKeys: String, CodingKey {
        case narration = "narrationScript"
        case scenes
    }
}

extension TutorAI {
    public func videoScript(for cards: [String], length: VideoLength) async throws -> VideoScript {
        let prompt = """
            You are creating a \(length.seconds)-second educational video. Given the lecture content below, create:

            1. A narration script of AT MOST \(length.narrationWords) words, paced to finish within \
            \(length.seconds) seconds of natural speech — it must not run over. \
            It should be engaging, clear, and educational — like a documentary narrator.

            2. Exactly \(length.sceneCount) scene descriptions for \(VideoLength.secondsPerScene)-second video segments. Each scene \
            should visually illustrate part of the narration with cinematic motion. \
            Describe camera movements, subjects, and visual style. The scenes must be purely \
            visual with ambient sound only: no dialogue, speech, singing, or quoted text, and \
            no on-screen text or labels. Keep imagery symbolic and family-friendly — avoid \
            violence, weapons, suffering, and identifiable real or historical people (use \
            anonymous, stylized figures instead) so the scenes pass video safety filters.

            Lecture content:
            \(cards.joined(separator: "\n\n").prefix(3000))
            """
        let schema = """
            {
              "type": "object",
              "properties": {
                "narrationScript": {"type": "string", "description": "The full narration text"},
                "scenes": {
                  "type": "array",
                  "minItems": \(length.sceneCount),
                  "maxItems": \(length.sceneCount),
                  "items": {
                    "type": "object",
                    "properties": {"prompt": {"type": "string", "description": "The scene description"}},
                    "required": ["prompt"]
                  }
                }
              },
              "required": ["narrationScript", "scenes"]
            }
            """
        let script: VideoScript = try await client.generate(GenerationRequest(prompt: prompt, schema: schema))
        guard !script.scenePrompts.isEmpty else { throw AIError.unreadableAnswer }
        return script
    }
}
