import Foundation

/// Guards against a MetalWhisper 0.2.2 bug that makes every model narrower than large/turbo
/// return an empty transcript.
///
/// `generateWithEncoderOutput:` rebuilds the encoder output's shape by trying hidden sizes
/// 1280, 512, 384, 192 and taking the first that divides the element count. Because
/// 1500 × d is a multiple of 1280 for every Whisper size, it always picks 1280; for
/// tiny/base/small/medium that shape is wrong, generate fails, and `transcribeAudio`
/// swallows the error and returns zero segments.
public enum ModelCompatibility {
    public static let supportedHiddenSize = 1280
    static let encoderFrames = 1500
    static let libraryCandidates = [1280, 512, 384, 192]

    public struct Unsupported: Error, Equatable, LocalizedError {
        public let hiddenSize: Int

        public var errorDescription: String? {
            "This model's hidden size is \(hiddenSize), and MetalWhisper 0.2.2 can only decode models with hidden size 1280 "
                + "(large-v1/v2/v3, turbo, distil-large-v2/v3 and their fine-tunes). Smaller models finish with an empty transcript, "
                + "so pick a large or turbo model."
        }
    }

    /// What the library will assume for an encoder output with this many float elements.
    public static func libraryInferredHiddenSize(elements: Int) -> Int {
        libraryCandidates.first { elements % $0 == 0 } ?? elements / encoderFrames
    }

    public static func isSupported(hiddenSize: Int) -> Bool {
        hiddenSize > 0 && libraryInferredHiddenSize(elements: encoderFrames * hiddenSize) == hiddenSize
    }

    public static func check(hiddenSize: Int) throws {
        guard isSupported(hiddenSize: hiddenSize) else { throw Unsupported(hiddenSize: hiddenSize) }
    }

    /// Reads d_model from `MWTranscriber.encodeSilenceTest()` output, e.g. "[1, 1500, 384]".
    public static func hiddenSize(fromEncoderShape shape: String) -> Int? {
        let numbers = shape
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }
        guard numbers.count == 3 else { return nil }
        return numbers[2]
    }
}
