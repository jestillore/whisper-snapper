import AVFoundation
import XCTest
@testable import SnapperCore

/// Regression tests for "Audio decode failed: … (OSStatus error -39.)".
///
/// MetalWhisper 0.2.2 decodes files with `AVAudioFile.read(into:frameCount:)` and treats any
/// error as fatal. On current macOS that call throws eofErr (-39) once the last frame has been
/// read, so every file failed to transcribe. The app now decodes audio itself.
final class AudioDecoderTests: XCTestCase {
    private var sandbox: URL!

    override func setUpWithError() throws {
        sandbox = FileManager.default.temporaryDirectory.appendingPathComponent("DecoderTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: sandbox)
    }

    /// Documents the OS behaviour behind the bug; if this starts failing, the workaround may be unnecessary.
    func testAVAudioFileReadPastEndThrowsOnThisOS() throws {
        let url = try makeTone(name: "probe.wav", seconds: 0.5, sampleRate: 16_000, channels: 1, settings: wavSettings)
        let file = try AVAudioFile(forReading: url)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096)!
        var thrown: Error?
        var read: AVAudioFramePosition = 0
        while thrown == nil {
            do { try file.read(into: buffer, frameCount: 4096) } catch { thrown = error; break }
            if buffer.frameLength == 0 { break }
            read += AVAudioFramePosition(buffer.frameLength)
        }
        XCTAssertEqual(read, file.length, "all frames are read before the end")
        if let thrown {
            XCTAssertEqual((thrown as NSError).code, -39, "end of file is reported as eofErr")
        }
    }

    func testDecodesWavToSixteenKilohertzMono() async throws {
        let url = try makeTone(name: "stereo44k.wav", seconds: 1.5, sampleRate: 44_100, channels: 2, settings: wavSettings)
        let audio = try await AudioDecoder.decode(url: url)

        XCTAssertEqual(audio.duration, 1.5, accuracy: 0.02)
        XCTAssertEqual(audio.samples.count, audio.data.count / MemoryLayout<Float>.size)
        XCTAssertEqual(Double(audio.samples.count), 1.5 * 16_000, accuracy: 320)
        let peak = audio.samples.map(abs).max() ?? 0
        XCTAssertGreaterThan(peak, 0.2, "tone survives resampling")
        XCTAssertLessThanOrEqual(peak, 1.01)
    }

    func testDecodesAIFFAndM4A() async throws {
        let aiff = try makeTone(name: "tone.aiff", seconds: 1, sampleRate: 22_050, channels: 1, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: true, AVLinearPCMIsFloatKey: false,
        ])
        let m4a = try makeTone(name: "tone.m4a", seconds: 1, sampleRate: 44_100, channels: 1, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVEncoderBitRateKey: 64_000,
        ])
        for url in [aiff, m4a] {
            let audio = try await AudioDecoder.decode(url: url)
            XCTAssertEqual(audio.duration, 1, accuracy: 0.1, url.lastPathComponent)
        }
    }

    func testRejectsFileWithoutAudio() async throws {
        let url = sandbox.appendingPathComponent("notes.txt")
        try "not audio".write(to: url, atomically: true, encoding: .utf8)
        do {
            _ = try await AudioDecoder.decode(url: url)
            XCTFail("decoding a text file should throw")
        } catch {
            XCTAssertEqual(error as? AudioDecoderError, .noAudioTrack("notes.txt"))
        }
    }

    // MARK: - Fixtures

    private let wavSettings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsFloatKey: false,
    ]

    private func makeTone(name: String, seconds: Double, sampleRate: Double, channels: AVAudioChannelCount,
                          settings: [String: Any]) throws -> URL {
        let url = sandbox.appendingPathComponent(name)
        var fileSettings = settings
        fileSettings[AVSampleRateKey] = sampleRate
        fileSettings[AVNumberOfChannelsKey] = channels
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: channels)!
        let frames = AVAudioFrameCount(seconds * sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for channel in 0..<Int(channels) {
            let data = buffer.floatChannelData![channel]
            for i in 0..<Int(frames) {
                data[i] = Float(0.5 * sin(2 * .pi * 440 * Double(i) / sampleRate))
            }
        }
        do {
            let file = try AVAudioFile(forWriting: url, settings: fileSettings,
                                       commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buffer)
        }
        return url
    }
}
