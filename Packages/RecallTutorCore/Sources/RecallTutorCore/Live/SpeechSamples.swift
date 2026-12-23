import Accelerate
import Foundation

/// Turns the voice model's audio (24 kHz mono 16-bit PCM) into samples for playback.
public enum SpeechSamples {
    public static let sampleRate: Double = 24_000

    /// The samples exactly as the model made them. Making them louder here distorts the
    /// voice, so volume is left to the phone's volume buttons.
    public static func decode(_ data: Data) -> [Float] {
        let pcm = data.withUnsafeBytes { bytes in
            (0..<bytes.count / 2).map { bytes.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self) }
        }
        return vDSP.multiply(1 / 32_768, vDSP.integerToFloatingPoint(pcm, floatingPointType: Float.self))
    }
}
