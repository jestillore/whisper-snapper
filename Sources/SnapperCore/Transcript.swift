import Foundation

public struct TranscriptWord: Equatable, Sendable, Codable {
    public var word: String
    public var start: Double
    public var end: Double
    public var probability: Double

    public init(word: String, start: Double, end: Double, probability: Double) {
        self.word = word
        self.start = start
        self.end = end
        self.probability = probability
    }
}

public struct TranscriptSegment: Equatable, Sendable, Codable, Identifiable {
    public var id: Int
    public var start: Double
    public var end: Double
    public var text: String
    public var words: [TranscriptWord]?

    public init(id: Int, start: Double, end: Double, text: String, words: [TranscriptWord]? = nil) {
        self.id = id
        self.start = start
        self.end = end
        self.text = text
        self.words = words
    }
}

public struct Transcript: Equatable, Sendable, Codable {
    public var language: String?
    public var languageProbability: Double?
    public var duration: Double?
    public var segments: [TranscriptSegment]

    public init(language: String? = nil, languageProbability: Double? = nil, duration: Double? = nil, segments: [TranscriptSegment]) {
        self.language = language
        self.languageProbability = languageProbability
        self.duration = duration
        self.segments = segments
    }

    /// Full transcript text, one segment per line.
    public var plainText: String {
        segments.map { $0.text.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
    }
}
