import AVFoundation
import Foundation

/// 16 kHz mono float32 PCM, the input Whisper expects.
public struct DecodedAudio: Sendable {
    public static let sampleRate: Double = 16_000

    /// Little-endian float32 samples, ready for `MWTranscriber.transcribeAudio`.
    public let data: Data

    public var sampleCount: Int { data.count / MemoryLayout<Float>.size }
    public var duration: Double { Double(sampleCount) / Self.sampleRate }
    public var samples: [Float] {
        data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
}

public enum AudioDecoderError: Error, LocalizedError, Equatable {
    case noAudioTrack(String)
    case readerFailed(String)

    public var errorDescription: String? {
        switch self {
        case .noAudioTrack(let name): return "“\(name)” has no audio track that macOS can read."
        case .readerFailed(let reason): return "Couldn't decode the audio: \(reason)"
        }
    }
}

/// Decodes any audio or video file AVFoundation can open into 16 kHz mono float32.
///
/// Why not MetalWhisper's own decoder: in 0.2.2 it reads with `AVAudioFile.read(into:)` and treats
/// any error as fatal, but current macOS throws eofErr (-39) at the end of every file, so every
/// transcription failed. `AVAssetReader` signals the end by returning nil instead, and also resamples,
/// downmixes and handles video containers.
public enum AudioDecoder {
    public static func decode(url: URL, isCancelled: @Sendable () -> Bool = { false }) async throws -> DecodedAudio {
        let asset = AVURLAsset(url: url)
        let tracks: [AVAssetTrack]
        do {
            tracks = try await asset.loadTracks(withMediaType: .audio)
        } catch {
            throw AudioDecoderError.noAudioTrack(url.lastPathComponent)
        }
        guard let track = tracks.first else { throw AudioDecoderError.noAudioTrack(url.lastPathComponent) }

        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            throw AudioDecoderError.readerFailed(error.localizedDescription)
        }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: DecodedAudio.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        guard reader.canAdd(output) else { throw AudioDecoderError.readerFailed("unsupported audio format") }
        reader.add(output)
        guard reader.startReading() else {
            throw AudioDecoderError.readerFailed(reader.error?.localizedDescription ?? "the reader didn't start")
        }

        var data = Data()
        if let seconds = try? await asset.load(.duration).seconds, seconds.isFinite, seconds > 0 {
            data.reserveCapacity(Int(seconds * DecodedAudio.sampleRate) * MemoryLayout<Float>.size)
        }

        while let sampleBuffer = output.copyNextSampleBuffer() {
            if isCancelled() {
                reader.cancelReading()
                throw CancellationError()
            }
            guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            guard length > 0 else { continue }
            let start = data.count
            data.count += length
            let status = data.withUnsafeMutableBytes { raw in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length,
                                           destination: raw.baseAddress!.advanced(by: start))
            }
            guard status == kCMBlockBufferNoErr else {
                reader.cancelReading()
                throw AudioDecoderError.readerFailed("OSStatus \(status)")
            }
        }

        if reader.status == .failed {
            throw AudioDecoderError.readerFailed(reader.error?.localizedDescription ?? "unknown error")
        }
        return DecodedAudio(data: data)
    }
}
