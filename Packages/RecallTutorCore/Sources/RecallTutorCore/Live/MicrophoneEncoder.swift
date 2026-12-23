import Foundation

/// Turns microphone audio at any sample rate into what Gemini expects: 16 kHz mono
/// 16-bit PCM.
///
/// Each output sample is the average of the input it covers, which also filters out
/// sounds too high for 16 kHz. Whatever is left over at the end of a chunk starts the
/// next, so nothing is lost or repeated where chunks meet.
public struct MicrophoneEncoder: Sendable {
    public static let sampleRate = 16_000.0

    /// How many input samples make one output sample.
    private let ratio: Double
    private var sum = 0.0
    /// How much input `sum` covers.
    private var covered = 0.0

    public init(inputRate: Double) {
        ratio = max(inputRate, 1) / Self.sampleRate
    }

    public mutating func encode(_ samples: some Collection<Float>) -> Data {
        var output: [Int16] = []
        output.reserveCapacity(Int(Double(samples.count) / ratio) + 1)
        for sample in samples {
            var remaining = 1.0
            while covered + remaining >= ratio {
                let part = ratio - covered
                output.append(Self.pcm((sum + Double(sample) * part) / ratio))
                remaining -= part
                sum = 0
                covered = 0
            }
            sum += Double(sample) * remaining
            covered += remaining
        }
        return output.withUnsafeBytes { Data($0) }
    }

    private static func pcm(_ sample: Double) -> Int16 {
        Int16((min(max(sample, -1), 1) * 32_767).rounded())
    }
}
