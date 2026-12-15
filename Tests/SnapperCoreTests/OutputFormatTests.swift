import XCTest
@testable import SnapperCore

final class OutputFormatTests: XCTestCase {
    private let transcript = Transcript(
        language: "en",
        languageProbability: 0.98,
        duration: 3725.5,
        segments: [
            TranscriptSegment(id: 0, start: 0, end: 2.5, text: " Hello there.",
                              words: [TranscriptWord(word: " Hello", start: 0, end: 1.2, probability: 0.9),
                                      TranscriptWord(word: " there.", start: 1.2, end: 2.5, probability: 0.8)]),
            TranscriptSegment(id: 1, start: 3723.0, end: 3725.456, text: " General\tKenobi.",
                              words: [TranscriptWord(word: " General", start: 3723.0, end: 3724.0, probability: 0.7),
                                      TranscriptWord(word: " Kenobi.", start: 3724.0, end: 3725.456, probability: 0.95)]),
        ]
    )

    func testTimestamp() {
        XCTAssertEqual(OutputFormat.timestamp(0, separator: ","), "00:00:00,000")
        XCTAssertEqual(OutputFormat.timestamp(3725.456, separator: ","), "01:02:05,456")
        XCTAssertEqual(OutputFormat.timestamp(59.9996, separator: "."), "00:01:00.000")
        XCTAssertEqual(OutputFormat.timestamp(-1, separator: "."), "00:00:00.000")
    }

    func testPlainText() {
        XCTAssertEqual(OutputFormat.txt.render(transcript), "Hello there.\nGeneral\tKenobi.\n")
    }

    func testSRT() {
        XCTAssertEqual(OutputFormat.srt.render(transcript), """
        1
        00:00:00,000 --> 00:00:02,500
        Hello there.

        2
        01:02:03,000 --> 01:02:05,456
        General\tKenobi.

        """)
    }

    func testVTT() {
        XCTAssertEqual(OutputFormat.vtt.render(transcript), """
        WEBVTT

        00:00:00.000 --> 00:00:02.500
        Hello there.

        01:02:03.000 --> 01:02:05.456
        General\tKenobi.

        """)
    }

    func testTSVEscapesTabs() {
        XCTAssertEqual(OutputFormat.tsv.render(transcript), "start\tend\ttext\n0\t2500\tHello there.\n3723000\t3725456\tGeneral Kenobi.\n")
    }

    func testWordLevelSubtitles() {
        let srt = OutputFormat.srt.render(transcript, wordLevel: true)
        XCTAssertTrue(srt.hasPrefix("1\n00:00:00,000 --> 00:00:01,200\nHello\n\n2\n00:00:01,200 --> 00:00:02,500\nthere.\n"), srt)
        XCTAssertTrue(srt.contains("\n4\n01:02:04,000 --> 01:02:05,456\nKenobi.\n"), srt)
    }

    /// MetalWhisper returns sub-word pieces (" Whis", "per"); a piece without leading space continues the previous word.
    func testWordLevelMergesSubwordPieces() {
        let pieces = Transcript(segments: [
            TranscriptSegment(id: 0, start: 0, end: 1.4, text: " Hello Whisper Snapper.", words: [
                TranscriptWord(word: " Hello", start: 0, end: 0.28, probability: 0.7),
                TranscriptWord(word: " Whis", start: 0.52, end: 0.7, probability: 0.9),
                TranscriptWord(word: "per", start: 0.7, end: 0.9, probability: 0.9),
                TranscriptWord(word: " Sna", start: 0.9, end: 1.1, probability: 0.9),
                TranscriptWord(word: "pper.", start: 1.1, end: 1.4, probability: 0.9),
            ]),
            // A segment's first piece starts a new word even without a leading space.
            TranscriptSegment(id: 1, start: 2, end: 3, text: "Next", words: [
                TranscriptWord(word: "Next", start: 2, end: 3, probability: 0.9),
            ]),
        ])
        XCTAssertEqual(OutputFormat.tsv.render(pieces, wordLevel: true),
                       "start\tend\ttext\n0\t280\tHello\n520\t900\tWhisper\n900\t1400\tSnapper.\n2000\t3000\tNext\n")
    }

    func testWordLevelFallsBackToSegmentsWithoutWords() {
        let noWords = Transcript(segments: [TranscriptSegment(id: 0, start: 0, end: 1, text: "Hi")])
        XCTAssertEqual(OutputFormat.srt.render(noWords, wordLevel: true), OutputFormat.srt.render(noWords))
    }

    func testJSONRoundTrips() throws {
        let json = OutputFormat.json.render(transcript)
        let decoded = try JSONDecoder().decode(Transcript.self, from: Data(json.utf8))
        XCTAssertEqual(decoded, transcript)
    }

    func testEmptyTranscript() {
        let empty = Transcript(segments: [])
        XCTAssertEqual(OutputFormat.srt.render(empty), "")
        XCTAssertEqual(OutputFormat.vtt.render(empty), "WEBVTT\n\n")
        XCTAssertEqual(OutputFormat.txt.render(empty), "\n")
    }
}
