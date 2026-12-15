import Foundation

public enum OutputFormat: String, CaseIterable, Identifiable, Sendable {
    case txt, srt, vtt, json, tsv

    public var id: String { rawValue }

    public var fileExtension: String { rawValue }

    public var displayName: String {
        switch self {
        case .txt: return "Plain text (.txt)"
        case .srt: return "SubRip subtitles (.srt)"
        case .vtt: return "WebVTT subtitles (.vtt)"
        case .json: return "JSON (.json)"
        case .tsv: return "Tab-separated (.tsv)"
        }
    }

    /// Renders the transcript in this format.
    ///
    /// When `wordLevel` is true and segments carry word timings, subtitle formats (SRT/VTT/TSV)
    /// emit one cue per word; JSON always includes words when present.
    public func render(_ transcript: Transcript, wordLevel: Bool = false) -> String {
        switch self {
        case .txt:
            return transcript.plainText + "\n"
        case .srt:
            return Self.renderSRT(cues(transcript, wordLevel: wordLevel))
        case .vtt:
            return Self.renderVTT(cues(transcript, wordLevel: wordLevel))
        case .tsv:
            return Self.renderTSV(cues(transcript, wordLevel: wordLevel))
        case .json:
            return Self.renderJSON(transcript)
        }
    }

    struct Cue: Equatable {
        var start: Double
        var end: Double
        var text: String
    }

    func cues(_ transcript: Transcript, wordLevel: Bool) -> [Cue] {
        if wordLevel {
            var cues: [Cue] = []
            for segment in transcript.segments {
                for (index, piece) in (segment.words ?? []).enumerated() {
                    // Sub-word pieces (no leading space) continue the previous word in the same segment.
                    let continues = index > 0 && !(piece.word.first?.isWhitespace ?? true) && !cues.isEmpty
                    if continues {
                        cues[cues.count - 1].end = piece.end
                        cues[cues.count - 1].text += piece.word
                    } else {
                        cues.append(Cue(start: piece.start, end: piece.end, text: piece.word.trimmingCharacters(in: .whitespaces)))
                    }
                }
            }
            if !cues.isEmpty { return cues }
        }
        return transcript.segments.map {
            Cue(start: $0.start, end: $0.end, text: $0.text.trimmingCharacters(in: .whitespaces))
        }
    }

    private static func renderSRT(_ cues: [Cue]) -> String {
        cues.enumerated().map { index, cue in
            "\(index + 1)\n\(timestamp(cue.start, separator: ",")) --> \(timestamp(cue.end, separator: ","))\n\(cue.text)\n"
        }.joined(separator: "\n")
    }

    private static func renderVTT(_ cues: [Cue]) -> String {
        var out = "WEBVTT\n\n"
        out += cues.map { cue in
            "\(timestamp(cue.start, separator: ".")) --> \(timestamp(cue.end, separator: "."))\n\(cue.text)\n"
        }.joined(separator: "\n")
        return out
    }

    /// Same layout as OpenAI Whisper's TSV writer: integer milliseconds.
    private static func renderTSV(_ cues: [Cue]) -> String {
        var out = "start\tend\ttext\n"
        for cue in cues {
            let text = cue.text.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
            out += "\(Int((cue.start * 1000).rounded()))\t\(Int((cue.end * 1000).rounded()))\t\(text)\n"
        }
        return out
    }

    private static func renderJSON(_ transcript: Transcript) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(transcript), let string = String(data: data, encoding: .utf8) else {
            return "{}\n"
        }
        return string + "\n"
    }

    /// `HH:MM:SS,mmm` (SRT) or `HH:MM:SS.mmm` (VTT).
    static func timestamp(_ seconds: Double, separator: Character) -> String {
        let totalMillis = max(0, Int((seconds * 1000).rounded()))
        let hours = totalMillis / 3_600_000
        let minutes = (totalMillis % 3_600_000) / 60_000
        let secs = (totalMillis % 60_000) / 1000
        let millis = totalMillis % 1000
        return String(format: "%02d:%02d:%02d%@%03d", hours, minutes, secs, String(separator), millis)
    }
}
