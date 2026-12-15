import AVFoundation
import Foundation
import MetalWhisper
import SnapperCore

/// Thin wrapper around MetalWhisper. All methods block and must run off the main thread,
/// one at a time (the view model guarantees that: it runs a single job at a time).
final class WhisperEngine: @unchecked Sendable {
    private var transcriber: MWTranscriber?
    private var loadedKey: String?

    /// Downloads (if needed) and returns the local folder of a model alias or "owner/name" repo ID.
    func resolveModel(_ identifier: String,
                      progress: @escaping (_ fileName: String, _ bytes: Int64, _ total: Int64) -> Void) throws -> String {
        try MWModelManager.shared().resolveModel(identifier) { bytes, total, fileName in
            progress(fileName, bytes, total)
        }
    }

    func isCached(_ identifier: String) -> Bool {
        MWModelManager.shared().isModelCached(identifier)
    }

    /// Loads the model onto the GPU, reusing the loaded one if path and compute type are unchanged.
    /// Throws `ModelCompatibility.Unsupported` for models this MetalWhisper build would silently
    /// turn into an empty transcript.
    func loadModel(at path: String, computeType: ComputeTypeOption) throws {
        let key = "\(path)|\(computeType.rawValue)"
        if loadedKey == key, transcriber != nil { return }
        transcriber = nil
        loadedKey = nil
        let candidate = try MWTranscriber(modelPath: path, computeType: computeType.metalWhisperValue)
        // Runs the encoder once on silence; its output shape tells us the real hidden size.
        let shape = try candidate.encodeSilenceTest()
        if let hidden = ModelCompatibility.hiddenSize(fromEncoderShape: shape) {
            try ModelCompatibility.check(hiddenSize: hidden)
        }
        transcriber = candidate
        loadedKey = key
    }

    /// Runs a transcription on decoded 16 kHz mono audio. `onSegment` is called for each decoded
    /// segment; return false to stop early.
    ///
    /// Uses `transcribeAudio` rather than `transcribeURL`: MetalWhisper 0.2.2's file decoder fails on
    /// current macOS (see `AudioDecoder`).
    func transcribe(audio: DecodedAudio,
                    settings: TranscriptionSettings,
                    onSegment: @escaping (TranscriptSegment) -> Bool) throws -> Transcript {
        guard let transcriber else {
            throw NSError(domain: "WhisperSnapper", code: 1, userInfo: [NSLocalizedDescriptionKey: "No model is loaded."])
        }

        let options = MWTranscriptionOptions.defaults()
        options.wordTimestamps = settings.wordTimestamps
        options.beamSize = UInt(max(1, settings.beamSize))
        options.temperatures = try parseTemperatures(settings.temperatures).map { NSNumber(value: $0) }
        let prompt = settings.initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        options.initialPrompt = prompt.isEmpty ? nil : prompt
        options.hotwords = normalizeHotwords(settings.hotwords)

        var info: MWTranscriptionInfo?
        let segments = try transcriber.transcribeAudio(
            audio.data,
            language: settings.languageCode,
            task: "transcribe",
            options: options.toDictionary(),
            segmentHandler: { segment, stop in
                if !onSegment(Self.convert(segment)) {
                    stop.pointee = true
                }
            },
            info: &info
        )

        return Transcript(
            language: info?.language,
            languageProbability: info.map { Double($0.languageProbability) },
            duration: info.map { Double($0.duration) },
            segments: segments.map(Self.convert)
        )
    }

    /// Audio length in seconds, shown as soon as a file is picked.
    static func duration(of url: URL) async -> Double? {
        let asset = AVURLAsset(url: url)
        guard let time = try? await asset.load(.duration), time.isNumeric else { return nil }
        let seconds = time.seconds
        return seconds.isFinite && seconds > 0 ? seconds : nil
    }

    private static func convert(_ segment: MWTranscriptionSegment) -> TranscriptSegment {
        TranscriptSegment(
            id: Int(segment.segmentId),
            start: Double(segment.start),
            end: Double(segment.end),
            text: segment.text,
            words: segment.words?.map {
                TranscriptWord(word: $0.word, start: Double($0.start), end: Double($0.end), probability: Double($0.probability))
            }
        )
    }
}

private extension ComputeTypeOption {
    var metalWhisperValue: MWComputeType {
        switch self {
        case .auto: return .default
        case .float16: return .float16
        case .float32: return .float32
        case .int8: return .int8
        case .int8Float16: return .int8Float16
        case .int8Float32: return .int8Float32
        }
    }
}
